// 실서버 경로 화면 흐름 — 백엔드 응답 형식의 가짜 서버로 로그인부터 리뷰까지 돈다 (실서버 모드 전용)
// flutter test test/qa/qa_real_flow_test.dart --timeout 60s
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:space_hub/main.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/models/user_session.dart';
import 'package:space_hub/services/api_service.dart';
import 'package:space_hub/services/notification_service.dart';

import '../support/fake_backend.dart';
import 'qa_harness.dart';

Future<void> _login(WidgetTester tester, {String password = 'password123'}) async {
  SharedPreferences.setMockInitialValues({'hasSeenOnboarding': true});
  await tester.pumpWidget(RepaintBoundary(key: qaRootKey, child: const SpaceHubApp()));
  await settle(tester);
  await skipOnboarding(tester);
  await tapText(tester, '이메일로 로그인');
  await settle(tester);
  final fields = find.byType(TextField);
  await tester.enterText(fields.at(0), 'guest@test.com');
  await tester.enterText(fields.at(1), password);
  await settle(tester);
  await tapText(tester, '로그인', contains: false, last: true);
  await settle(tester, const Duration(seconds: 3));
}

Future<void> _finish(WidgetTester tester) async {
  writeQaReport();
  NotificationService.instance.stop();
  await tester.pumpWidget(const SizedBox());
  await settle(tester, const Duration(seconds: 11));
  UserSession.instance.clear();
  kPosts.clear();
  kServices.clear();
  kChatRooms.clear();
}

void main() {
  final skip = ApiService.isMockMode;
  setUpAll(loadQaFonts);

  testWidgets('로그인 → 제안 수락 → 채팅 → 결제 → 리뷰', (tester) async {
    setUpQaView(tester, folder: 'real_flow');
    final server = FakeBackend();
    await http.runWithClient(() async {
      await _login(tester);
      await shot(tester, '01_home');
      // ignore: avoid_print
      print('로그인 직후 요청 ${server.requests.length}건: ${server.requests.toSet().join(', ')}');
      expect(UserSession.instance.userId, FakeBackend.guestId);
      expect(find.textContaining('게스트'), findsWidgets);

      await tab(tester, '탐색');
      await tapText(tester, '요청 보드');
      await settle(tester);
      await shot(tester, '02_board');
      await tapText(tester, '20명 펜션 찾아요');
      await settle(tester);
      await shot(tester, '03_post');
      expect(find.text('₩800,000'), findsWidgets);

      await tapText(tester, '최저가 수락');
      await settle(tester);
      await tapText(tester, '견적 수락 ✓');
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '04_accepted');
      expect(server.requests, contains('PATCH /quotes/200/accept'));
      await tapText(tester, '채팅하기', last: true);
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '05_chat');
      await tester.enterText(find.byType(TextField).last, '안녕하세요');
      await settle(tester);
      await tester.tap(find.byIcon(Icons.send_rounded));
      await settle(tester);
      await shot(tester, '06_sent');
      expect(server.requests, contains('POST /chatrooms/300/messages'));

      await tab(tester, '마이');
      await settle(tester);
      await tapText(tester, '예약 내역');
      await settle(tester);
      await shot(tester, '07_reservation');
      await tapText(tester, '결제하기', contains: false);
      await settle(tester);
      await tapText(tester, '카카오페이');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -900), warnIfMissed: false);
      await settle(tester);
      await tapText(tester, '주문 내용을 확인했으며');
      await tapText(tester, '결제', last: true);
      await settle(tester, const Duration(seconds: 4));
      await shot(tester, '08_paid');
      expect(server.requests, containsAll(['POST /payments/prepare', 'POST /payments/confirm']));

      await tapText(tester, '확인', contains: false, last: true);
      await settle(tester);
      await shot(tester, '08b_reservation_paid');
      expect(find.text('결제완료'), findsOneWidget);
      await back(tester);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -500), warnIfMissed: false);
      await settle(tester);
      await tapText(tester, '리뷰 작성 대기');
      await settle(tester);
      await tapText(tester, '리뷰 쓰기');
      await settle(tester);
      await tester.tap(find.byIcon(Icons.star_border_rounded).last, warnIfMissed: false);
      await settle(tester);
      await tapText(tester, '리뷰 등록하기');
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '08c_review_done');
      expect(server.requests, contains('POST /reviews'));
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  testWidgets('호스트: 견적 제출 → 수정 → 보낸 견적 → 받은 예약 확정', (tester) async {
    setUpQaView(tester, folder: 'real_flow_host');
    final server = FakeBackend(asHost: true);
    await http.runWithClient(() async {
      await _login(tester);
      await tab(tester, '탐색');
      await tapText(tester, '요청 보드');
      await settle(tester);
      await tapText(tester, '20명 펜션 찾아요');
      await settle(tester);
      await tapText(tester, '이 요청에 견적 보내기');
      await settle(tester);
      await shot(tester, '01_quote_sheet');
      var fields = find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField));
      await tester.enterText(fields.first, '700000');
      await tester.enterText(fields.last, '바비큐장 포함이에요');
      await tapText(tester, '제출하기', last: true);
      await settle(tester, const Duration(seconds: 3));
      await shot(tester, '02_submitted');
      expect(server.requests, contains('POST /quotes'));
      expect(find.textContaining('보낸 견적 ₩700,000'), findsOneWidget);

      await tapText(tester, '보낸 견적');
      await settle(tester);
      fields = find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField));
      await tester.enterText(fields.first, '650000');
      await tapText(tester, '수정하기', contains: false);
      await settle(tester, const Duration(seconds: 3));
      await shot(tester, '03_edited');
      expect(server.requests, contains('PATCH /quotes/200'));
      expect(find.textContaining('보낸 견적 ₩650,000'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await settle(tester);
      await tab(tester, '마이');
      await settle(tester);
      await tapText(tester, '내가 보낸 견적');
      await settle(tester);
      await shot(tester, '04_sent_quotes');
      expect(find.text('₩650,000'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);

      await tapText(tester, '받은 예약 요청');
      await settle(tester);
      await shot(tester, '05_host_reservations');
      await tapText(tester, '예약 확정하기');
      await settle(tester, const Duration(seconds: 3));
      await shot(tester, '06_confirmed');
      expect(server.requests, contains('PATCH /reservations/401/confirm'));
      expect(find.text('처리한 예약'), findsOneWidget);
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  testWidgets('틀린 비밀번호는 서버 안내를 보여주고 로그인하지 않는다', (tester) async {
    setUpQaView(tester, folder: 'real_flow');
    final server = FakeBackend();
    await http.runWithClient(() async {
      await _login(tester, password: 'wrong');
      await shot(tester, '09_wrong_password');
      expect(find.textContaining('비밀번호가 올바르지 않습니다'), findsOneWidget);
      expect(UserSession.instance.userId, isNull);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  testWidgets('서버 오류가 나도 화면은 멈추지 않고 안내한다', (tester) async {
    setUpQaView(tester, folder: 'real_flow');
    final server = FakeBackend()..failPaths.addAll(['/services', '/chatrooms', '/reservations/me']);
    await http.runWithClient(() async {
      await _login(tester);
      await shot(tester, '10_home_failed');
      await tab(tester, '채팅');
      await settle(tester);
      await shot(tester, '11_chat_failed');
      expect(find.text('채팅 목록을 불러오지 못했어요'), findsOneWidget);
      expect(find.text('다시 시도'), findsWidgets);
      await tab(tester, '마이');
      await settle(tester);
      await tapText(tester, '예약 내역');
      await settle(tester);
      await shot(tester, '12_reservations_failed');
      expect(find.textContaining('불러오지 못했어요'), findsWidgets);
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);
}
