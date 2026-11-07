// 채팅방이 하나도 없는 계정의 채팅 탭 — 안내 버튼이 조건 올리기로 이어지는지 (Mock 모드)
// 데모 계정은 제안을 보낸 사장님 방이 있어서(qa_tour) 다른 계정으로 확인한다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/user_session.dart';
import 'package:space_hub/screens/chat_page.dart';

import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('빈 채팅 화면의 버튼이 조건 올리기를 연다', (tester) async {
    setUpQaView(tester, folder: 'chat_empty');
    UserSession.instance.setUser(name: '새 손님', email: 'new@spacehub.test', token: 'mock', userId: 2);
    var opened = 0;
    await tester.pumpWidget(RepaintBoundary(
      key: qaRootKey,
      child: MaterialApp(home: Scaffold(body: ChatPage(onOpenRequest: () => opened++))),
    ));
    await settle(tester);
    await shot(tester, '01_empty');
    expect(find.text('아직 채팅이 없어요'), findsOneWidget);
    expect(await tapText(tester, '조건 올리고 제안 받기 →'), isTrue);
    expect(opened, 1);
    writeQaReport();
  });
}
