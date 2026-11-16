// QA 투어 공용 도구 — 휴대폰 크기로 앱을 띄우고, 화면을 PNG로 저장하고, Flutter 오류(overflow 등)를 모은다.
// 실행: flutter test test/qa/qa_tour_test.dart --dart-define=MOCK_MODE=true
// 결과: build/qa/<설정>/*.png, build/qa/<설정>/errors.txt
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:space_hub/main.dart';
import 'package:space_hub/models/user_session.dart';

final qaRootKey = GlobalKey();
final qaErrors = <String>[];
Directory _outDir = Directory('build/qa');
String? _currentStep;

/// 투어를 돌릴 화면 설정 — 기본 폰, 작은 폰, 큰 글씨
class QaDevice {
  final String name;
  final Size size; // 논리 픽셀
  final double textScale;
  const QaDevice(this.name, this.size, {this.textScale = 1.0});
}

const qaPhone = QaDevice('phone', Size(390, 844));
const qaSmall = QaDevice('small', Size(360, 640));
const qaLargeText = QaDevice('large_text', Size(390, 844), textScale: 1.3);
const qaSmallLarge = QaDevice('small_large', Size(360, 640), textScale: 1.3); // 작은 폰 + 큰 글씨 — 둘이 겹칠 때 가장 많이 깨졌다 (11/9 에뮬레이터)
const qaWeb = QaDevice('web', Size(1280, 800)); // 노트북 웹 — 넓은 화면에서는 앱이 가운데 폰 폭으로 모인다(main.dart builder)
const qaXl = QaDevice('xl', Size(360, 640), textScale: 2.0); // 안드로이드 14 최대 글자 크기 — 앱이 1.4배로 줄여 보여 준다(main.dart)

/// 한글 글꼴·Material 아이콘을 실제처럼 불러온다 (안 하면 글자가 네모로 나온다)
Future<void> loadQaFonts() async {
  final noto = FontLoader('Noto Sans KR');
  for (final w in ['Regular', 'Bold', 'Black']) {
    noto.addFont(rootBundle.load('assets/fonts/NotoSansKR-$w.ttf'));
  }
  await noto.load();
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null) {
    final icons = File('$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) {
      final loader = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
      await loader.load();
    }
  }
}

/// 화면 크기·글자 배율을 고정하고 오류 수집을 시작한다. 결과는 `build/qa/<folder>/` 로
// 흐름 테스트를 다른 화면 조건으로: --dart-define=QA_DEVICE=small, large_text, small_large 또는 web
const _deviceOverride = String.fromEnvironment('QA_DEVICE');

void setUpQaView(WidgetTester tester, {QaDevice device = qaPhone, String? folder}) {
  if (_deviceOverride == 'small') device = qaSmall;
  if (_deviceOverride == 'large_text') device = qaLargeText;
  if (_deviceOverride == 'small_large') device = qaSmallLarge;
  if (_deviceOverride == 'web') device = qaWeb;
  if (_deviceOverride == 'xl') device = qaXl;
  if (folder != null && _deviceOverride.isNotEmpty) folder = '${folder}_$_deviceOverride';
  tester.view.physicalSize = device.size * 3;
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = device.textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  _outDir = Directory('build/qa/${folder ?? device.name}')..createSync(recursive: true);
  final ellipsisFile = File('${_outDir.path}/ellipsis.txt');
  if (ellipsisFile.existsSync()) ellipsisFile.deleteSync();
  qaErrors.clear();
  _currentStep = 'start';
  UserSession.instance.clear(); // 앞 테스트의 데모 로그인이 남아 있지 않게
  final original = FlutterError.onError;
  addTearDown(() => FlutterError.onError = original); // 안 돌려놓으면 테스트 프레임워크가 실패로 처리한다
  FlutterError.onError = (details) {
    // 테스트 자체의 실패(expect 등)는 프레임워크에 넘겨야 이유가 보이고 다음 테스트로 넘어간다
    if (details.library == 'Flutter test framework') {
      original?.call(details);
      return;
    }
    final text = details.exceptionAsString();
    final msg = text.split('\n').first;
    // 테스트 환경에서는 네트워크 이미지가 항상 실패하므로 제외
    if (msg.contains('HTTP request failed') || msg.contains('NetworkImage')) return;
    // overflow는 어느 위젯인지 알 수 있게 앱 코드 위치(lib/…dart:줄)를 같이 남긴다
    final where = RegExp(r'lib/[\w/]+\.dart:\d+').firstMatch(details.toString())?.group(0);
    final line = '[${_currentStep ?? '-'}] $msg${where == null ? '' : '  ↳ $where'}';
    if (!qaErrors.contains(line)) qaErrors.add(line); // 같은 위치에서 여러 번 나는 오류는 한 번만
  };
}

/// 데모 계정으로 로그인한 상태에서 시작 (온보딩 건너뜀)
Future<void> startLoggedIn(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({'hasSeenOnboarding': true});
  await tester.pumpWidget(RepaintBoundary(key: qaRootKey, child: const SpaceHubApp()));
  await settle(tester);
  await skipOnboarding(tester);
  await tapText(tester, '데모로 둘러보기');
  await settle(tester, const Duration(seconds: 3));
}

/// 온보딩이 보이면 건너뛴다 (테스트는 main()을 거치지 않아 "온보딩 봤음" 값을 읽지 않는다)
Future<void> skipOnboarding(WidgetTester tester) async {
  final skip = find.text('건너뛰기');
  if (skip.evaluate().isNotEmpty) {
    await tester.tap(skip.first, warnIfMissed: false);
    await settle(tester);
  }
}

/// 입력칸이 있으면 글자를 넣는다. 없으면 기록만 하고 넘어간다
Future<bool> typeInto(WidgetTester tester, String text, {int index = 0}) async {
  final f = find.byType(TextField);
  if (f.evaluate().length <= index) {
    qaErrors.add('[${_currentStep ?? '-'}] 입력칸 없음');
    return false;
  }
  await tester.enterText(f.at(index), text);
  await settle(tester);
  return true;
}

/// 애니메이션이 끝날 때까지 프레임을 조금씩 넘긴다 (무한 애니메이션이 있어도 멈추지 않게 시간 제한)
Future<void> settle(WidgetTester tester, [Duration total = const Duration(milliseconds: 1500)]) async {
  final steps = total.inMilliseconds ~/ 100;
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// 현재 화면을 `build/qa/<설정>/<name>.png` 로 저장
Future<void> shot(WidgetTester tester, String name) async {
  _currentStep = name;
  await settle(tester, const Duration(milliseconds: 600));
  final boundary = qaRootKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('${_outDir.path}/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
  _recordEllipsis(boundary, name);
  _recordSuspicious(boundary, name);
}

/// 화면 안에서 "…"로 잘린 글자를 `ellipsis.txt`에 모은다 — 작은 폰·큰 글씨에서 숫자·핵심 정보가 잘리는 곳을 찾으려고(오류는 아님)
final _ellipsisSeen = <String>{};
void _recordEllipsis(RenderObject root, String shotName) {
  final screen = root.paintBounds;
  final found = <String>[];
  void visit(RenderObject o) {
    if (o is RenderParagraph && o.overflow == TextOverflow.ellipsis && o.didExceedMaxLines && o.attached && o.hasSize) {
      final topLeft = MatrixUtils.transformPoint(o.getTransformTo(root), Offset.zero);
      if (screen.overlaps(topLeft & o.size)) {
        final text = o.text.toPlainText().replaceAll('⁠', '').replaceAll('\n', ' ');
        final key = '${_outDir.path}|$text';
        if (_ellipsisSeen.add(key)) found.add('[$shotName] $text');
      }
    }
    o.visitChildren(visit);
  }
  root.visitChildren(visit);
  if (found.isEmpty) return;
  File('${_outDir.path}/ellipsis.txt').writeAsStringSync('${found.join('\n')}\n', mode: FileMode.append);
}

/// [text]가 들어간 글자를 찾는다. 단어 단위 줄바꿈(keepWords)이 넣은 단어 결합 문자(U+2060)는 무시한다
Finder findTextLoose(String text) => find.byWidgetPredicate((w) {
      // find.textContaining과 같은 대상(Text, EditableText)만 본다
      final s = w is Text ? (w.data ?? w.textSpan?.toPlainText()) : w is EditableText ? w.controller.text : null;
      return s != null && s.replaceAll('⁠', '').contains(text);
    }, description: 'text containing "$text" (U+2060 무시)');

/// 글자가 보이면 누른다. 없으면 기록만 하고 넘어간다 (투어가 중간에 멈추지 않게)
Future<bool> tapText(WidgetTester tester, String text, {bool contains = true, bool last = false}) async {
  final f = contains ? findTextLoose(text) : find.text(text);
  // 작은 폰·큰 글씨에서는 목록이 길어져 아직 안 그려진 아래쪽에 있을 수 있다 — 보이는 세로 목록을 조금씩 내려 본다
  final lists = find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical).hitTestable();
  for (var i = 0; i < 8 && f.evaluate().isEmpty && lists.evaluate().isNotEmpty; i++) {
    await tester.drag(lists.first, const Offset(0, -250), warnIfMissed: false);
    await settle(tester, const Duration(milliseconds: 300));
  }
  if (f.evaluate().isEmpty) {
    qaErrors.add('[${_currentStep ?? '-'}] 찾을 수 없음: "$text"');
    return false;
  }
  final target = last ? f.last : f.first;
  // 화면 가운데로 — 맨 위에 맞추면 상세 화면의 고정 상단바, 맨 아래면 하단 버튼 막대에 가려 누름이 빗나간다
  final element = target.evaluate().first;
  if (Scrollable.maybeOf(element) != null) {
    await Scrollable.ensureVisible(element, alignment: 0.5);
  }
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(target, warnIfMissed: false);
  await settle(tester);
  return true;
}

/// 긴 목록 아래쪽이라 아직 안 그려진 글자가 나올 때까지 목록을 내린다 (작은 폰·큰 글씨에서 요청서의 인원 칸 등)
Future<bool> scrollToText(WidgetTester tester, String text) async {
  final f = find.text(text);
  final lists = find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical).hitTestable();
  for (var i = 0; i < 8 && f.evaluate().isEmpty && lists.evaluate().isNotEmpty; i++) {
    await tester.drag(lists.first, const Offset(0, -250), warnIfMissed: false);
    await settle(tester, const Duration(milliseconds: 300));
  }
  return f.evaluate().isNotEmpty;
}

/// 기간 달력에서 20일과 바로 다음 날(같은 달 21일)을 고른다.
/// 달력은 여러 달을 이어 그려서 '21'을 따로 찾으면 다른 달이 잡혀 몇 달짜리 기간이 된다
Future<void> pickOvernightRange(WidgetTester tester) async {
  // 누르면 달력이 다시 그려지므로, 같은 줄에 20·21이 함께 화면 안에 있는 쌍을 먼저 정하고 좌표로 누른다.
  // 첫 달의 20일은 지났을 수 있어 뒤쪽(나중 달) 쌍부터 본다
  final height = tester.view.physicalSize.height / tester.view.devicePixelRatio;
  bool onScreen(Offset p) => p.dy > 340 && p.dy < height - 40; // 달력 머리(요일 줄) 아래만
  final twenties = find.text('20');
  final nexts = find.text('21');
  for (var i = twenties.evaluate().length - 1; i >= 0; i--) {
    final from = tester.getCenter(twenties.at(i));
    if (!onScreen(from)) continue;
    for (var j = 0; j < nexts.evaluate().length; j++) {
      final to = tester.getCenter(nexts.at(j));
      if ((to.dy - from.dy).abs() <= 2 && to.dx > from.dx) {
        await tester.tapAt(from);
        await settle(tester);
        await tester.tapAt(to);
        await settle(tester);
        return;
      }
    }
  }
  qaErrors.add('[${_currentStep ?? '-'}] 화면 안에서 20·21일 쌍을 찾을 수 없음');
}

Future<bool> tapIcon(WidgetTester tester, IconData icon, {bool last = false}) async {
  final f = find.byIcon(icon);
  if (f.evaluate().isEmpty) {
    qaErrors.add('[${_currentStep ?? '-'}] 아이콘 없음: $icon');
    return false;
  }
  await tester.tap(last ? f.last : f.first, warnIfMissed: false);
  await settle(tester);
  return true;
}

/// 하단 탭 이동
Future<void> tab(WidgetTester tester, String label) async {
  final f = find.text(label);
  if (f.evaluate().isEmpty) return;
  await tester.tap(f.last, warnIfMissed: false); // 하단 탭바가 마지막에 그려진다
  await settle(tester);
}

/// 요청서 열기 — 탐색 상단 "조건 올리기" → 카테고리 시트.
/// 홈의 "첫 조건 올리고 제안 받기"는 내 요청이 없을 때만 보여서(데모 계정은 요청이 있다) 탐색 버튼을 쓴다.
Future<void> openRequestForm(WidgetTester tester, String category, {String? sheetShot}) async {
  await tab(tester, '탐색');
  await tapText(tester, '조건 올리기');
  if (sheetShot != null) await shot(tester, sheetShot);
  await tapText(tester, category, last: true);
  await settle(tester);
}

/// 화면 안의 첫 스크롤 영역을 밀어 아래쪽을 캡처
Future<void> scrollShot(WidgetTester tester, String name, {double by = 700}) async {
  final s = find.byType(Scrollable);
  if (s.evaluate().isEmpty) return;
  await tester.drag(s.first, Offset(0, -by), warnIfMissed: false);
  await shot(tester, name);
}

Future<void> scrollToTop(WidgetTester tester) async {
  final s = find.byType(Scrollable);
  if (s.evaluate().isEmpty) return;
  await tester.drag(s.first, const Offset(0, 3000), warnIfMissed: false);
  await settle(tester);
}

/// 뒤로 가기 — 화면의 뒤로 버튼을 먼저 찾고, 없으면 Navigator pop
Future<void> back(WidgetTester tester) async {
  // 시트가 떠 있으면 시스템 뒤로가기처럼 시트부터 닫는다 (큰 글씨에서 시트가 화면을 다 덮으면 아래 화면의 뒤로 버튼을 못 누른다)
  if (find.byType(BottomSheet).evaluate().isNotEmpty) {
    await tester.state<NavigatorState>(find.byType(Navigator).last).maybePop();
    await settle(tester);
    return;
  }
  for (final icon in [Icons.chevron_left, Icons.chevron_left_rounded, Icons.arrow_back_ios_new_rounded, Icons.arrow_back_rounded, Icons.arrow_back, Icons.close_rounded, Icons.close]) {
    final f = find.byIcon(icon);
    if (f.evaluate().isNotEmpty) {
      await tester.tap(f.last, warnIfMissed: false);
      await settle(tester);
      return;
    }
  }
  final nav = tester.state<NavigatorState>(find.byType(Navigator).last);
  await nav.maybePop();
  await settle(tester);
}

void writeQaReport() {
  File('${_outDir.path}/errors.txt').writeAsStringSync(qaErrors.isEmpty ? '(오류 없음)\n' : '${qaErrors.join('\n')}\n');
}

/// 키보드(300dp, 안드로이드 기본 키보드 높이 근처)가 올라와도 [label] 버튼이 키보드 위에 다 보이고 화면이 넘치지 않는지 본다.
/// 확인 뒤 키보드를 내린다. 작은 폰에서는 화면의 절반이 키보드라 시트·창의 버튼이 가려지기 쉽다(11/9 리뷰 시트)
/// [focus]를 주면 그 칸을 먼저 눌러 둔다 — 실제로는 칸을 눌러야 키보드가 뜨고, 목록 안의 칸이면 그 칸이 보이게 스크롤된다
Future<void> expectAboveKeyboard(WidgetTester tester, String label, String shotName, {Finder? focus}) async {
  const keyboard = 300.0;
  final before = qaErrors.length;
  if (focus != null) {
    await tester.showKeyboard(focus);
    await settle(tester);
  }
  tester.view.viewInsets = const FakeViewPadding(bottom: keyboard * 3);
  await settle(tester);
  await shot(tester, shotName);
  final visibleBottom = (tester.view.physicalSize.height - keyboard * 3) / tester.view.devicePixelRatio;
  // 기본 버튼(Elevated 등)이면 버튼 전체, 직접 만든 버튼(로그인·AI 픽 등)이면 글자를 감싼 누름 영역, 그것도 없으면 글자 자체
  final text = find.text(label, skipOffstage: false).last;
  final styled = find.ancestor(of: text, matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
  final tappable = find.ancestor(of: text, matching: find.byWidgetPredicate((w) => w is InkWell || w is GestureDetector));
  final button = styled.evaluate().isNotEmpty ? styled.last : tappable.evaluate().isNotEmpty ? tappable.first : text;
  final rect = tester.getRect(button);
  final focusRect = focus == null ? null : tester.getRect(focus);
  tester.view.resetViewInsets();
  await settle(tester);
  expect(qaErrors.skip(before).where((e) => e.contains('overflowed')), isEmpty, reason: '$shotName: 키보드가 올라오면 넘친다');
  expect(rect.bottom, lessThanOrEqualTo(visibleBottom + 0.5), reason: '$shotName: "$label" 버튼이 키보드에 가린다');
  if (focusRect != null) {
    expect(focusRect.top, lessThan(visibleBottom - 24), reason: '$shotName: 쓰고 있는 칸이 키보드에 가린다');
  }
}

/// 홈 위쪽 손님/사장님 모드 전환 — 두 칸이면 가려는 쪽을, 좁은 화면의 칩 하나면 지금 모드 칩을 누른다
Future<void> switchMode(WidgetTester tester, {required bool toHost}) async {
  final want = toHost ? '사장님' : '손님';
  final other = toHost ? '손님' : '사장님';
  final both = find.text(want).evaluate().isNotEmpty && find.text(other).evaluate().isNotEmpty;
  if (both) {
    await tapText(tester, want, contains: false);
  } else if (find.text(other).evaluate().isNotEmpty) {
    // 좁은 화면 칩은 지금 모드만 보인다 — 다른 모드 칩이면 눌러 바꾸고, 이미 가려는 모드면 그대로 둔다
    await tapText(tester, other, contains: false);
  }
  await settle(tester);
}

/// 화면에 보이면 안 되는 글자 — 값이 비어 구분자만 남은 " · ", 보간 실패("null", "Instance of", "NaN"), 빈 금액("₩0"은 제외)
/// `suspicious.txt`에 모은다(테스트 파일마다 따로 돌아 지우지 않고 이어 붙인다 — 실행 전에 `rm build/qa/*/suspicious.txt`). Q344에서 바로 예약 제목이 " · "만 남았는데 아무 테스트도 몰랐다(Q347) → 같은 종류를 화면 전체에서 찾는다
final _suspiciousSeen = <String>{};
final _suspiciousPatterns = <RegExp>[
  RegExp(r'\bnull\b'),
  RegExp(r'Instance of'),
  RegExp(r'\bNaN\b|\bInfinity\b'),
  // 앞뒤 값이 다 빠져 구분자만 남은 글(" · "). "35명 · ", " · 대청호스테이"처럼 Row·Wrap에 나눠 그린 조각은 정상이라 잡지 않는다
  RegExp(r'^\s*[·|,/]\s*$'),
  RegExp(r'\s·\s+·\s'), // 가운데 값이 빠진 구분자
  RegExp(r'₩\s*($|[^\d])'), // 금액이 빠진 ₩
  RegExp(r'\$\{|\$[a-zA-Z_]'), // 보간되지 않은 코드 조각
  RegExp(r'\(\s*\)|\[\s*\]|\{\s*\}'), // 빈 괄호
];
/// 일부러 따로 그린 조각 — 줄 사이 꾸밈 점("  ·  ", 앞뒤 공백 두 칸), 두 Text로 나눈 Wrap 앞부분
bool _intendedPiece(String text) => text == '  ·  ';
void _recordSuspicious(RenderObject root, String shotName) {
  final screen = root.paintBounds;
  final found = <String>[];
  void visit(RenderObject o) {
    if (o is RenderParagraph && o.attached && o.hasSize) {
      final topLeft = MatrixUtils.transformPoint(o.getTransformTo(root), Offset.zero);
      final text = o.text.toPlainText().replaceAll('⁠', '').replaceAll('\n', ' ');
      if (screen.overlaps(topLeft & o.size) && !_intendedPiece(text) && _suspiciousPatterns.any((p) => p.hasMatch(text))) {
        if (_suspiciousSeen.add('${_outDir.path}|$text')) found.add('[$shotName] «$text»');
      }
    }
    o.visitChildren(visit);
  }
  root.visitChildren(visit);
  if (found.isEmpty) return;
  File('${_outDir.path}/suspicious.txt').writeAsStringSync('${found.join('\n')}\n', mode: FileMode.append);
}
