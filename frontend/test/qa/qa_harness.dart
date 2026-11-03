// QA 투어 공용 도구 — 휴대폰 크기로 앱을 띄우고, 화면을 PNG로 저장하고, Flutter 오류(overflow 등)를 모은다.
// 실행: flutter test test/qa --dart-define=MOCK_MODE=true
// 결과: build/qa/*.png, build/qa/errors.txt
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final qaRootKey = GlobalKey();
final qaErrors = <String>[];
final _outDir = Directory('build/qa');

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

/// 390x844(아이폰 14 크기) @3x 로 고정하고 오류 수집을 시작한다
void setUpQaView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  _outDir.createSync(recursive: true);
  final original = FlutterError.onError;
  addTearDown(() => FlutterError.onError = original); // 안 돌려놓으면 테스트 프레임워크가 실패로 처리한다
  FlutterError.onError = (details) {
    final msg = details.exceptionAsString().split('\n').first;
    // 테스트 환경에서는 네트워크 이미지가 항상 실패하므로 제외
    if (msg.contains('HTTP request failed') || msg.contains('NetworkImage')) return;
    qaErrors.add('[${_currentStep ?? '-'}] $msg');
  };
}

String? _currentStep;

/// 애니메이션이 끝날 때까지 프레임을 조금씩 넘긴다 (무한 애니메이션이 있어도 멈추지 않게 시간 제한)
Future<void> settle(WidgetTester tester, [Duration total = const Duration(milliseconds: 1500)]) async {
  final steps = total.inMilliseconds ~/ 100;
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// 현재 화면을 `build/qa/<name>.png` 로 저장
Future<void> shot(WidgetTester tester, String name) async {
  _currentStep = name;
  await settle(tester, const Duration(milliseconds: 600));
  final boundary = qaRootKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('${_outDir.path}/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

/// 글자가 보이면 누른다. 없으면 기록만 하고 넘어간다 (투어가 중간에 멈추지 않게)
Future<bool> tapText(WidgetTester tester, String text, {bool contains = true}) async {
  final f = contains ? find.textContaining(text) : find.text(text);
  if (f.evaluate().isEmpty) {
    qaErrors.add('[${_currentStep ?? '-'}] 찾을 수 없음: "$text"');
    return false;
  }
  await tester.ensureVisible(f.first);
  await tester.tap(f.first, warnIfMissed: false);
  await settle(tester);
  return true;
}

Future<bool> tapIcon(WidgetTester tester, IconData icon) async {
  final f = find.byIcon(icon);
  if (f.evaluate().isEmpty) {
    qaErrors.add('[${_currentStep ?? '-'}] 아이콘 없음: $icon');
    return false;
  }
  await tester.tap(f.first, warnIfMissed: false);
  await settle(tester);
  return true;
}

void writeQaReport() {
  File('${_outDir.path}/errors.txt').writeAsStringSync(qaErrors.isEmpty ? '(오류 없음)\n' : '${qaErrors.join('\n')}\n');
}
