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

  // 견적으로 열린 방은 대화가 없어도 제안서가 대화 첫머리에 보인다 — 목록 미리보기에는 견적 설명이 있는데
  // 방에 들어가면 "첫 메시지를 보내…"만 있어 빈 방처럼 보였다(에뮬레이터 시연 3단계)
  testWidgets('제안으로 열린 빈 채팅방에 제안서 카드가 보이고 누르면 수락 창이 열린다', (tester) async {
    setUpQaView(tester, folder: 'chat_quote_card');
    await startLoggedIn(tester);
    await tab(tester, '채팅');
    expect(await tapText(tester, '대청호스테이'), isTrue);
    await settle(tester);
    await shot(tester, '01_quote_card');
    expect(find.text('대청호스테이님의 제안서'), findsOneWidget);
    expect(find.text('₩950,000'), findsOneWidget);
    expect(find.text('1인 약 ₩31,700'), findsOneWidget); // 요청 상세와 같은 1인당 금액
    expect(find.text('첫 메시지를 보내 일정을 조율해보세요'), findsNothing);
    expect(await tapText(tester, '자세히 보고 수락하기'), isTrue);
    await settle(tester);
    await shot(tester, '02_quote_sheet');
    expect(find.text('받은 제안'), findsOneWidget);
    expect(qaErrors, isEmpty);
    writeQaReport();
  });
}
