// 사장님 메뉴에서 새 요청 알림 키워드로 바로 가는지 (Mock 모드)
// 서버는 새 요청을 키워드를 등록한 사장님에게만 알린다 — 알림 설정 깊은 곳에만 있으면 사장님이 모르고 지나간다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('사장님 메뉴 → 새 요청 알림 키워드', (tester) async {
    setUpQaView(tester, folder: 'keyword_entry');
    await startLoggedIn(tester); // 데모 계정은 사장님
    await tab(tester, '마이');
    await tester.scrollUntilVisible(find.text('새 요청 알림 키워드'), 300, scrollable: find.byType(Scrollable).first);
    expect(await tapText(tester, '새 요청 알림 키워드'), isTrue);
    await settle(tester);
    await shot(tester, '01_keyword_settings');
    expect(find.text('키워드 알림'), findsOneWidget);
    expect(find.textContaining('키워드가 들어간 새 요청글이 올라오면'), findsOneWidget);
    // 작은 화면에서도 키워드 입력칸이 화면 안에 보이게 내려 둔다
    final input = tester.getRect(find.widgetWithText(TextField, '예) 워크숍, 바비큐, 청주'));
    expect(input.bottom, lessThan(tester.view.physicalSize.height / tester.view.devicePixelRatio - 60));
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('새 요청 알림 키워드'), findsOneWidget); // 뒤로가기로 마이로
    writeQaReport();
  });

  // 같은 키워드를 또 넣으면 칩이 두 개가 되던 것 (11/9 large_text 투어에서 "워크숍"이 두 번 보임)
  testWidgets('같은 키워드는 한 번만 등록된다', (tester) async {
    setUpQaView(tester, folder: 'keyword_duplicate');
    await startLoggedIn(tester);
    await tab(tester, '마이');
    await tester.scrollUntilVisible(find.text('새 요청 알림 키워드'), 300, scrollable: find.byType(Scrollable).first);
    await tapText(tester, '새 요청 알림 키워드');
    await settle(tester);
    final input = find.widgetWithText(TextField, '예) 워크숍, 바비큐, 청주');
    for (final word in ['중복확인', ' 중복확인 ']) {
      await tester.enterText(input, word);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
    }
    await shot(tester, '01_duplicate_blocked');
    expect(find.textContaining('중복확인'), findsOneWidget);
    expect(find.text('이미 등록한 키워드예요'), findsOneWidget);
    writeQaReport();
  });
}
