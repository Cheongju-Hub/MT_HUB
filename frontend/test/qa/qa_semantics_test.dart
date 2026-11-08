// 아이콘만 있는 버튼이 화면 읽기 프로그램(톡백·보이스오버)에서 이름으로 읽히는지 (Mock 모드)
// 전에는 홈의 알림 종·찜 하트·마이의 설정·채팅 보내기가 "버튼"으로만 읽혔다.
// 같은 버튼들의 누르는 영역이 안드로이드 권장 48×48 이상인지도 본다 (전에는 종 40, 프로필·설정 36).
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'qa_harness.dart';

/// 이름표가 붙은 위젯의 GestureDetector 크기 (이름표가 안쪽 아이콘에 있으면 감싸는 쪽, 바깥 Semantics면 안쪽)
Size tapAreaOf(WidgetTester tester, Finder labelled) {
  final outer = find.ancestor(of: labelled.first, matching: find.byType(GestureDetector));
  final inner = find.descendant(of: labelled.first, matching: find.byType(GestureDetector));
  return tester.getSize(inner.evaluate().isNotEmpty ? inner.first : outer.first);
}

void expectTapArea48(WidgetTester tester, Finder labelled, String what) {
  final size = tapAreaOf(tester, labelled);
  expect(size.width >= 48 && size.height >= 48, isTrue, reason: '$what 누르는 영역 $size');
}

void main() {
  setUpAll(loadQaFonts);

  testWidgets('아이콘 버튼에 이름이 있다: 알림·찜·설정', (tester) async {
    final semantics = tester.ensureSemantics();
    setUpQaView(tester, folder: 'semantics');
    await startLoggedIn(tester);

    expect(find.bySemanticsLabel(RegExp(r'^알림')), findsWidgets); // 안 읽은 알림이 있으면 개수까지
    expectTapArea48(tester, find.bySemanticsLabel(RegExp(r'^알림')), '홈 알림 종');
    expectTapArea48(tester, find.bySemanticsLabel('마이페이지'), '홈 프로필 동그라미');
    await scrollShot(tester, '01_home_scrolled', by: 900);
    expect(find.bySemanticsLabel(RegExp(r'찜하기|찜 해제')), findsWidgets);

    await tab(tester, '마이');
    expect(find.bySemanticsLabel('설정'), findsWidgets);
    expectTapArea48(tester, find.bySemanticsLabel('설정'), '마이 설정');
    writeQaReport();
    semantics.dispose();
  });
}
