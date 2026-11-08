// 채팅에서 키보드의 "보내기"로 보낸 뒤에도 입력창 포커스(키보드)가 유지되는지 (Mock 모드)
// 11/8 에뮬레이터: 보낼 때마다 키보드가 닫혀, 이어서 쓰려면 입력창을 다시 눌러야 했다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('채팅: 키보드 보내기 후에도 계속 쓸 수 있다', (tester) async {
    setUpQaView(tester, folder: 'chat_keyboard');
    await startLoggedIn(tester);
    await tab(tester, '채팅');
    await settle(tester);
    expect(await tapText(tester, '대청호스테이'), isTrue);
    await settle(tester);
    final input = find.byType(TextField).last;
    await tester.tap(input);
    await tester.enterText(input, '주차 가능할까요');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await settle(tester);
    await shot(tester, '01_after_send');
    expect(find.text('주차 가능할까요'), findsOneWidget); // 보낸 메시지
    expect(tester.widget<EditableText>(find.byType(EditableText).last).focusNode.hasFocus, isTrue);
    writeQaReport();
  });
}
