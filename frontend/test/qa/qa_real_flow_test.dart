// 실서버 경로 화면 흐름 — 백엔드 응답 형식의 가짜 서버로 로그인부터 리뷰까지 돈다 (실서버 모드 전용)
// flutter test test/qa/qa_real_flow_test.dart --timeout 60s
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:space_hub/core/korean_text.dart';
import 'package:space_hub/main.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/models/user_session.dart';
import 'package:space_hub/services/api_service.dart';
import 'package:space_hub/services/notification_service.dart';
import 'package:space_hub/widgets/common.dart';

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

  // 운영 서버에서 홈 목록 조회가 2초 넘게 걸린다. 그동안 빈 목록으로 "처음 오신 분" 홈(오늘은 어떤 모임…, 이용 방법)이
  // 보였다가 "제안 N개가 도착했어요"로 바뀌던 것 — 불러오는 동안은 자리 표시만 보여야 한다
  testWidgets('서버가 느려도 로그인 직후 홈이 처음 오신 분 화면으로 깜빡이지 않는다', (tester) async {
    setUpQaView(tester, folder: 'real_slow_home');
    final server = FakeBackend()..slowPaths['/posts'] = const Duration(seconds: 6);
    await http.runWithClient(() async {
      SharedPreferences.setMockInitialValues({'hasSeenOnboarding': true});
      await tester.pumpWidget(RepaintBoundary(key: qaRootKey, child: const SpaceHubApp()));
      await settle(tester);
      await skipOnboarding(tester);
      await tapText(tester, '이메일로 로그인');
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'guest@test.com');
      await tester.enterText(fields.at(1), 'password123');
      await tapText(tester, '로그인', contains: false, last: true);
      await settle(tester, const Duration(milliseconds: 500)); // 로그인은 끝났고 목록은 아직
      await shot(tester, '01_loading');
      expect(find.byType(SkeletonBox), findsWidgets);
      expect(findTextLoose('어떤 모임'), findsNothing);
      expect(find.text('진행 중  0'), findsNothing);
      await settle(tester, const Duration(seconds: 6));
      await shot(tester, '02_loaded');
      expect(find.byType(SkeletonBox), findsNothing);
      expect(findTextLoose('가 도착했어요'), findsOneWidget);
    }, () => server.client);
    await _finish(tester);
  }, skip: skip);

  // 에뮬레이터에서 이메일을 잘못 넣었더니 비밀번호 칸이 빨개지고 그 아래에 "이메일 형식을 확인해주세요"가 떠서
  // 무엇을 고칠지 헷갈렸다 → 이메일 오류는 이메일 칸 아래에
  testWidgets('로그인: 이메일 형식 오류는 이메일 칸 아래에 보인다', (tester) async {
    setUpQaView(tester, folder: 'real_login_error');
    final server = FakeBackend();
    await http.runWithClient(() async {
      SharedPreferences.setMockInitialValues({'hasSeenOnboarding': true});
      await tester.pumpWidget(RepaintBoundary(key: qaRootKey, child: const SpaceHubApp()));
      await settle(tester);
      await skipOnboarding(tester);
      await tapText(tester, '이메일로 로그인');
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'guest@test');
      await tester.enterText(fields.at(1), 'password123');
      await tapText(tester, '로그인', contains: false, last: true);
      await settle(tester);
      await shot(tester, '01_email_error');
      final error = tester.getTopLeft(find.text('이메일 형식을 확인해주세요')).dy;
      expect(error, greaterThan(tester.getTopLeft(fields.at(0)).dy));
      expect(error, lessThan(tester.getTopLeft(fields.at(1)).dy), reason: '비밀번호 칸 위(이메일 칸 바로 아래)');
      expect(server.requests.where((r) => r.startsWith('POST /auth')), isEmpty);
      await tester.enterText(fields.at(0), 'guest@test.com'); // 고치면 바로 사라진다
      await settle(tester);
      expect(find.text('이메일 형식을 확인해주세요'), findsNothing);
    }, () => server.client);
    await _finish(tester);
  }, skip: skip);

  testWidgets('로그인 → 제안 수락 → 채팅 → 결제 → 리뷰', (tester) async {
    setUpQaView(tester, folder: 'real_flow');
    final server = FakeBackend();
    await http.runWithClient(() async {
      await _login(tester);
      await shot(tester, '01_home');
      // ignore: avoid_print
      print('로그인 직후 요청 ${server.requests.length}건: ${server.requests.toSet().join(', ')}');
      expect(UserSession.instance.userId, FakeBackend.guestId);
      expect(findTextLoose('손님'), findsWidgets);

      await tab(tester, '탐색');
      await tapText(tester, '요청 보드');
      await settle(tester);
      await shot(tester, '02_board');
      await tapText(tester, '20명 펜션 찾아요');
      await settle(tester);
      await shot(tester, '03_post');
      expect(find.text('₩800,000'), findsWidgets);

      // 단체 주최자가 고를 수 있게 1인당 금액과 사장님 서비스를 함께 보여준다
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -700), warnIfMissed: false);
      await settle(tester);
      await shot(tester, '03b_bid');
      expect(find.text('1인 약 ₩40,000'), findsOneWidget);
      expect(find.text('청주 숲속 펜션'), findsOneWidget);
      await tapText(tester, '서비스 보기');
      await settle(tester);
      await shot(tester, '03c_bid_service');
      expect(find.text('서비스 소개'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);

      await tapText(tester, '최저가 수락');
      await settle(tester);
      await tapText(tester, '제안 수락 ✓');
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
      // 수락했지만 아직 결제 전 — 배너가 결제로 이끈다
      expect(find.text('결제만 남았어요'), findsOneWidget);
      expect(find.text('결제하기'), findsOneWidget);
      expect(server.requests, contains('POST /chatrooms/300/messages'));

      await tab(tester, '마이');
      await settle(tester);
      await tapText(tester, '예약 내역');
      await settle(tester);
      await shot(tester, '07_reservation');
      // 어느 사장님과의 예약인지 보이고, 채팅으로 돌아갈 수 있다
      expect(find.textContaining('청주 숲속펜션'), findsWidgets);
      expect(find.text('사장님과 채팅'), findsOneWidget);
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
      expect(find.text('청주 숲속펜션님께 예약이 전달됐어요'), findsOneWidget); // 결제 완료 화면에 업체 이름

      await tapText(tester, '확인', contains: false, last: true);
      await settle(tester);
      await shot(tester, '08b_reservation_paid');
      expect(find.text('결제완료'), findsOneWidget);
      expect(find.text('확정'), findsOneWidget); // 결제하면 확정
      // 이용 전에는 리뷰를 쓸 수 없다 (팀 테스트 11/11 "예약만 해도 리뷰 쓰기 가능")
      expect(find.text('리뷰 쓰기'), findsNothing);
      // 이용이 끝난 뒤 예약 내역을 새로 불러오면 결제한 예약 카드에서 바로 리뷰를 쓴다 (리뷰 관리 화면 경로는 Mock 흐름 테스트가 확인)
      server.endStays();
      await tester.fling(find.byType(Scrollable).first, const Offset(0, 400), 1000, warnIfMissed: false);
      await settle(tester, const Duration(seconds: 2));
      expect(await tapText(tester, '리뷰 쓰기'), isTrue);
      await settle(tester);
      await tester.tap(find.byIcon(Icons.star_border_rounded).last, warnIfMissed: false);
      await settle(tester);
      await tapText(tester, '리뷰 등록하기');
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '08c_review_done');
      expect(server.requests, contains('POST /reviews'));
      expect(find.text('리뷰 쓰기'), findsNothing); // 쓴 뒤에는 다시 나오지 않는다
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  testWidgets('사장님: 견적 제출 → 수정 → 보낸 견적 → 받은 예약 확정', (tester) async {
    setUpQaView(tester, folder: 'real_flow_host');
    final server = FakeBackend(asHost: true);
    await http.runWithClient(() async {
      await _login(tester);
      // 사장님 홈: 맞는 새 요청과 확정 대기 예약을 먼저 보여준다
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '00_host_home');
      expect(find.text('사장님 현황'), findsOneWidget);
      // 인사도 사장님 할 일로 (손님용 "어떤 모임을 준비해요?"가 아니라) · 손님용 "진행 중 0 · 이용 방법"은 없다
      expect(findTextLoose('확정할 예약 1건'), findsOneWidget);
      expect(findTextLoose('어떤 모임'), findsNothing);
      expect(find.text('조건 올리기'), findsNothing);
      // 현황판 안에서 맞는 요청을 바로 연다 → 견적 보내기
      expect(find.text('견적 보내기 ›'), findsOneWidget);
      await tapText(tester, '견적 보내기 ›');
      await settle(tester);
      await shot(tester, '00b_host_home_request');
      expect(find.text('이 요청에 견적 보내기'), findsOneWidget);
      await back(tester);
      await settle(tester);
      await tapText(tester, '맞는 새 요청');
      await settle(tester);
      await shot(tester, '00_board_match');
      expect(find.text('전체 보기'), findsOneWidget); // 모아 보기가 켜진 채로 열린다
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
      await shot(tester, '02a_quote_sent');
      expect(findTextLoose('견적을 보냈어요!'), findsOneWidget);
      await tapText(tester, '확인', contains: false, last: true);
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

      // 견적을 보낸 글에서 그 글의 채팅방으로 바로 간다
      await tester.tap(find.byTooltip('채팅하기'));
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '03b_host_chat');
      expect(find.text('20명 펜션 찾아요'), findsOneWidget);
      expect(find.text('손님'), findsOneWidget);
      // 채팅의 견적서에서도 수락 전이면 바로 고칠 수 있다
      await tapText(tester, '확인', contains: false);
      await settle(tester);
      await shot(tester, '03b2_quote_sheet');
      expect(find.text('유효기간'), findsNothing);
      await tapText(tester, '견적 수정', contains: false);
      await settle(tester);
      await tester.enterText(find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField)).first, '600000');
      await tapText(tester, '수정하기', contains: false);
      await settle(tester, const Duration(seconds: 3));
      expect(server.requests.where((r) => r == 'PATCH /quotes/200').length, 2);
      await tester.binding.handlePopRoute();
      await settle(tester);
      await shot(tester, '03c_chat_list');
      expect(find.text('20명 펜션 찾아요'), findsOneWidget); // 목록에서도 어떤 요청인지 보인다
      expect(find.text('보낸 견적 ₩600,000'), findsOneWidget); // 메시지가 없으면 "채팅방이 생성됐어요" 대신 왜 생긴 방인지

      await tab(tester, '마이');
      await settle(tester);
      await tapText(tester, '내가 보낸 견적');
      await settle(tester);
      await shot(tester, '04_sent_quotes');
      expect(find.text('₩600,000'), findsOneWidget); // 채팅에서 고친 금액이 보낸 견적에도 반영된다
      expect(find.textContaining('20명 · 충북 청주'), findsOneWidget); // 어떤 모임인지 일정·인원·지역
      expect(await tapText(tester, '요청 보기 ›'), isTrue);
      await settle(tester);
      await shot(tester, '04b_sent_quote_post');
      expect(find.text('상세 내용'), findsOneWidget); // 요청 상세가 열린다
      expect(find.textContaining('보낸 견적 ₩600,000'), findsOneWidget); // 채팅에서 고친 금액 (캐시에 옛 금액이 남지 않게)
      expect(find.textContaining('손님 예산'), findsOneWidget); // 사장님 화면이라 "내 예산"이 아니다
      await tester.binding.handlePopRoute();
      await settle(tester);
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

  testWidgets('요청글 등록 → 수정 → 마감이 서버 ID로 동작한다', (tester) async {
    setUpQaView(tester, folder: 'real_flow_post');
    final server = FakeBackend();
    await http.runWithClient(() async {
      await _login(tester);
      await tapText(tester, '펜션', contains: false);
      await settle(tester);
      await tapText(tester, '날짜를 선택해주세요');
      await settle(tester);
      await tester.tap(find.byTooltip('다음 달'));
      await settle(tester);
      await tapText(tester, '15', contains: false, last: true);
      await tapText(tester, '확인', contains: false, last: true);
      await settle(tester);
      await shot(tester, '01_form');
      await tapText(tester, '사장님들께 제안 요청하기', last: true);
      await settle(tester);
      expect(findTextLoose('요청이 올라갔어요!'), findsOneWidget);
      await tapText(tester, '좋아요', contains: false);
      await settle(tester, const Duration(seconds: 3));
      await shot(tester, '02_created');
      expect(server.createdPost, isNotNull);
      expect(server.createdPost!['category'], 'PENSION');
      // 펜션 기본값은 1박 — 체크아웃은 다음 날이어야 한다
      final start = DateTime.parse(server.createdPost!['startDate'] as String);
      final end = DateTime.parse(server.createdPost!['endDate'] as String);
      expect(end.difference(start).inDays, 1);
      expect(kPosts.first.id, '101');

      if (find.textContaining('20명 펜션 찾아요').evaluate().isEmpty) await tapText(tester, '내 요청');
      await tapText(tester, '펜션 찾아요');
      await settle(tester);
      await shot(tester, '03_detail');
      // 제안이 아직 없으면 기다리는 동안 같은 카테고리 서비스를 바로 볼 수 있다
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -600), warnIfMissed: false);
      await settle(tester);
      await shot(tester, '03b_while_waiting');
      expect(find.text('기다리는 동안 펜션 둘러보기'), findsOneWidget);
      expect(find.text('청주 숲속 펜션'), findsWidgets);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000), warnIfMissed: false);
      await settle(tester);
      await tapText(tester, '요청 수정');
      await settle(tester);
      await tester.enterText(find.byType(TextField).first, '수정한 요청 제목');
      await settle(tester);
      await tapText(tester, '저장하기');
      await settle(tester, const Duration(seconds: 3));
      await shot(tester, '04_edited');
      expect(server.requests, contains('PATCH /posts/101'));
      expect(server.createdPost!['title'], '수정한 요청 제목');

      await tapText(tester, '요청 마감하기');
      await settle(tester);
      await shot(tester, '05_close_dialog');
      await tapText(tester, '마감하기', contains: false, last: true);
      await settle(tester, const Duration(seconds: 3));
      await shot(tester, '06_closed');
      expect(server.requests, contains('PATCH /posts/101/close'));

      // 끝난 내 요청은 같은 조건으로 다시 올릴 수 있다
      if (find.textContaining('수정한 요청 제목').evaluate().isEmpty) await tapText(tester, '내 요청');
      await tapText(tester, '수정한 요청 제목');
      await settle(tester);
      await tapText(tester, '같은 조건으로 다시 요청');
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '07_request_again');
      expect(find.text('사장님들께 제안 요청하기'), findsOneWidget);
      await scrollToText(tester, '20명'); // 가장 큰 글씨에서는 인원 칸이 화면 아래
      expect(find.text('20명'), findsWidgets); // 지난 요청의 인원이 채워진다
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  testWidgets('즉시 예약 → 결제 → 취소하면 환불로 남는다', (tester) async {
    setUpQaView(tester, folder: 'real_flow_booking');
    final server = FakeBackend();
    await http.runWithClient(() async {
      await _login(tester);
      await tab(tester, '탐색');
      await settle(tester);
      await tapText(tester, '청주 숲속 펜션');
      await settle(tester);
      await shot(tester, '01_service');
      await tapText(tester, '예약하기', contains: false);
      await settle(tester);
      await tapText(tester, '날짜를 선택해주세요');
      await settle(tester);
      await pickOvernightRange(tester);
      await tapText(tester, '저장');
      await settle(tester);
      await shot(tester, '02_dates');
      await tapText(tester, '예약하고 결제하기');
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '03_checkout');
      expect(server.requests, contains('POST /reservations'));
      await tapText(tester, '카카오페이');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -900), warnIfMissed: false);
      await settle(tester);
      await tapText(tester, '주문 내용을 확인했으며');
      await tapText(tester, '결제', last: true);
      await settle(tester, const Duration(seconds: 4));
      await shot(tester, '04_paid');
      expect(server.requests, contains('POST /payments/confirm'));
      await tapText(tester, '확인', contains: false, last: true);
      await settle(tester);
      await shot(tester, '04b_after_receipt');
      await tester.binding.handlePopRoute(); // 결제 뒤에는 서비스 상세로 돌아온다
      await settle(tester);

      await tab(tester, '마이');
      await settle(tester);
      await tapText(tester, '예약 내역');
      await settle(tester);
      await shot(tester, '05_reservation');
      // 바로 예약 카드 제목은 "서비스 · 옵션" — Q344에서 보간이 빠져 " · "만 보였는데 아무 테스트도 몰랐다 (Q347)
      expect(find.textContaining('청주 숲속 펜션 · 단체동 1박'), findsWidgets);
      await tapText(tester, '예약 취소');
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '06_refund_preview');
      expect(find.textContaining('500,000'), findsWidgets);
      await tapText(tester, '취소하기', last: true);
      await settle(tester, const Duration(seconds: 3));
      await shot(tester, '07_cancelled');
      expect(server.requests, contains('PATCH /reservations/402/cancel'));
      expect(find.text('취소됨'), findsOneWidget);
      expect(find.textContaining('환불 ₩500,000'), findsOneWidget);
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  testWidgets('세션이 만료되면 로그인 화면으로 돌아간다', (tester) async {
    setUpQaView(tester, folder: 'real_flow');
    final server = FakeBackend();
    await http.runWithClient(() async {
      ApiService.onSessionExpired = goToLoginAfterExpiry;
      await _login(tester);
      expect(find.text('이메일로 로그인'), findsNothing);
      server.expired = true;
      await tab(tester, '마이');
      await settle(tester, const Duration(seconds: 3));
      await shot(tester, '13_session_expired');
      expect(find.text('이메일로 로그인'), findsOneWidget);
      expect(UserSession.instance.token, isNull);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  testWidgets('회원가입 → 자동 로그인 → 홈', (tester) async {
    setUpQaView(tester, folder: 'real_flow_more');
    final server = FakeBackend();
    await http.runWithClient(() async {
      SharedPreferences.setMockInitialValues({'hasSeenOnboarding': true});
      await tester.pumpWidget(RepaintBoundary(key: qaRootKey, child: const SpaceHubApp()));
      await settle(tester);
      await skipOnboarding(tester);
      await tapText(tester, '이메일로 가입');
      await settle(tester);
      await tester.enterText(find.byType(TextField).first, '새 사용자');
      await settle(tester);
      await tapText(tester, '다음', contains: false, last: true);
      await settle(tester);
      await tester.enterText(find.byType(TextField).first, 'new@test.com');
      await settle(tester);
      await tapText(tester, '다음', contains: false, last: true);
      await settle(tester);
      await tester.enterText(find.byType(TextField).at(0), 'password123');
      await settle(tester);
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await settle(tester);
      await shot(tester, '01_password');
      await expectAboveKeyboard(tester, '다음', '01b_password_keyboard');
      await tapText(tester, '다음', contains: false, last: true);
      await settle(tester);
      await tapText(tester, '전체 동의하기');
      await settle(tester);
      await shot(tester, '02_terms');
      await tapText(tester, '가입하고 시작하기');
      await settle(tester, const Duration(seconds: 3));
      await shot(tester, '03_welcome');
      expect(server.requests, containsAll(['POST /users/signup', 'POST /users/login']));
      expect((await SharedPreferences.getInstance()).getBool('noti_marketing'), isTrue); // 전체 동의 → 혜택 알림 켜짐
      expect(UserSession.instance.token, 'access');
      expect(qaErrors, isEmpty);
      await tapText(tester, 'SPACE HUB 시작하기');
      await settle(tester, const Duration(seconds: 3));
      await shot(tester, '04_home');
      expect(find.text('홈'), findsOneWidget);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  testWidgets('회원가입: 이미 가입된 이메일이면 서버 이유와 함께 이메일 칸으로 돌아간다', (tester) async {
    setUpQaView(tester, folder: 'real_flow_more');
    final server = FakeBackend();
    await http.runWithClient(() async {
      SharedPreferences.setMockInitialValues({'hasSeenOnboarding': true});
      await tester.pumpWidget(RepaintBoundary(key: qaRootKey, child: const SpaceHubApp()));
      await settle(tester);
      await skipOnboarding(tester);
      await tapText(tester, '이메일로 가입');
      await settle(tester);
      await tester.enterText(find.byType(TextField).first, '새 사용자');
      await tapText(tester, '다음', contains: false, last: true);
      await settle(tester);
      await tester.enterText(find.byType(TextField).first, 'dup@test.com');
      await tapText(tester, '다음', contains: false, last: true);
      await settle(tester);
      await tester.enterText(find.byType(TextField).at(0), 'password123');
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tapText(tester, '다음', contains: false, last: true);
      await settle(tester);
      await tapText(tester, '전체 동의하기');
      await tapText(tester, '가입하고 시작하기');
      await settle(tester, const Duration(seconds: 3));
      await shot(tester, '05_signup_dup');
      expect(findTextLoose('이미 가입된 이메일입니다. 다른 이메일로 가입하거나 로그인해주세요'), findsOneWidget);
      expect(server.requests, isNot(contains('POST /users/login')));
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  testWidgets('찜 → 찜 목록, 키워드 알림 추가', (tester) async {
    setUpQaView(tester, folder: 'real_flow_more');
    final server = FakeBackend();
    await http.runWithClient(() async {
      await _login(tester);
      await tab(tester, '탐색');
      await settle(tester);
      // 단체 인원 조건: 최대 30명 서비스는 40명 이상에서 빠진다
      await tapText(tester, '40명 이상');
      await settle(tester);
      expect(find.text(keepWords('청주 숲속 펜션')), findsNothing);
      await tapText(tester, '20명 이상');
      await settle(tester);
      expect(find.text(keepWords('청주 숲속 펜션')), findsOneWidget);
      await tapText(tester, '인원 무관');
      await settle(tester);
      await tester.tap(find.byIcon(Icons.favorite_border_rounded).first);
      await settle(tester);
      expect(server.requests, contains('POST /wishes/10'));
      await tab(tester, '마이');
      await settle(tester);
      await tapText(tester, '찜 목록', last: true);
      await settle(tester);
      await shot(tester, '05_wishlist');
      expect(find.text('청주 숲속 펜션'), findsOneWidget);
      expect(find.text('0.0'), findsNothing); // 리뷰 없는 서비스는 나쁜 평점처럼 보이는 0.0 대신 신규
      expect(find.text('신규'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);

      final size = tester.view.physicalSize / tester.view.devicePixelRatio;
      for (var i = 0; i < 12 && find.text('알림 설정').hitTestable().evaluate().isEmpty; i++) {
        await tester.dragFrom(Offset(size.width / 2, size.height * 0.6), const Offset(0, -150));
        await tester.pump(const Duration(milliseconds: 400));
      }
      await tapText(tester, '알림 설정');
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '06_alarm_settings');
      // 손님에게는 사장님만 받는 알림(키워드 새 요청·내 서비스 리뷰)을 보이지 않는다 (Q311)
      expect(find.text('키워드 알림'), findsNothing);
      expect(find.text('리뷰 알림'), findsNothing);
      expect(find.text('제안·예약 알림'), findsOneWidget);

      // 기본값(마케팅만 꺼짐) 그대로 저장해도 서버 알림은 켜져 있어야 한다 — 꺼지면 서버가 모든 알림을 만들지 않는다
      // 가장 큰 글씨에서는 저장 버튼이 목록 아래쪽이라 아직 안 그려져 있다 — tapText가 목록을 내려 찾는다
      expect(await tapText(tester, '저장하기', contains: false), isTrue);
      await settle(tester, const Duration(seconds: 2));
      expect(server.requests, contains('PATCH /users/me/notification-setting'));
      expect(server.notificationsEnabled, isTrue);
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  // 사장님이기도 한 사람이 AI 픽을 쓰면 서버 결과에 자기 서비스가 섞여 온다 — 화면에서 뺀다
  testWidgets('사장님이 AI 픽을 하면 자기 서비스는 결과에 없다', (tester) async {
    setUpQaView(tester, folder: 'real_flow_host');
    final server = FakeBackend(asHost: true); // 서버 매칭 결과는 이 사장님의 서비스(청주 숲속 펜션) 하나
    await http.runWithClient(() async {
      await _login(tester);
      await settle(tester, const Duration(seconds: 2));
      // 사장님만 하는 계정은 사장님 모드로 시작한다(AI픽 탭 없음) — 손님 모드로 바꿔 직접 찾아본다
      expect(find.text('AI픽'), findsNothing);
      await switchMode(tester, toHost: false);
      await tab(tester, 'AI픽');
      await typeInto(tester, '청주에서 20명 펜션');
      await settle(tester);
      await tapText(tester, 'AI 매칭 시작하기');
      await settle(tester, const Duration(seconds: 4));
      await shot(tester, '14_aipick_own_excluded');
      expect(server.requests, contains('POST /ai-pick/matches'));
      expect(find.text('청주 숲속 펜션'), findsNothing);
      expect(find.text('지금 등록된 곳 중엔 딱 맞는 곳이 없어요'), findsOneWidget);
      // 맞는 곳이 없으면 요청을 올려 두는 길로 — 말한 조건이 채워진 요청서가 열린다
      expect(await tapText(tester, '요청 올려서 제안 받기'), isTrue);
      await settle(tester, const Duration(seconds: 2));
      expect(find.text('사장님들께 제안 요청하기'), findsOneWidget);
      await scrollToText(tester, '20명');
      expect(find.text('20명'), findsWidgets);
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  testWidgets('AI 픽 매칭 → 사장님에게 알림 보내기', (tester) async {
    setUpQaView(tester, folder: 'real_flow_more');
    final server = FakeBackend();
    await http.runWithClient(() async {
      await _login(tester);
      await tab(tester, 'AI픽');
      await typeInto(tester, '11월 20일 1박, 청주에서 20명. 예산 100만원, 바비큐 가능한 펜션');
      await settle(tester);
      await shot(tester, '08_aipick_input');
      await tapText(tester, 'AI 매칭 시작하기');
      await settle(tester, const Duration(seconds: 4));
      await shot(tester, '09_aipick_result');
      expect(server.requests, contains('POST /ai-pick/matches'));
      expect(find.textContaining('청주 숲속 펜션'), findsWidgets);
      await tapText(tester, '알림 보내기');
      await settle(tester, const Duration(seconds: 3));
      await shot(tester, '10_aipick_sent');
      expect(server.requests, contains('POST /ai-pick/notifications'));
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  // 보고 있는 채팅방의 메시지는 이미 화면에 나오므로 배너를 띄우지 않는다. 다른 탭에 있으면 띄운다
  testWidgets('보고 있는 채팅방의 메시지 알림은 배너를 띄우지 않는다', (tester) async {
    setUpQaView(tester, folder: 'real_flow_more');
    final server = FakeBackend();
    await http.runWithClient(() async {
      await _login(tester);
      await tab(tester, '채팅');
      await settle(tester);
      expect(await tapText(tester, '청주 숲속펜션'), isTrue);
      await settle(tester);
      Map<String, dynamic> msg(int id) => {
            'notificationId': id, 'type': 'MESSAGE_RECEIVED', 'message': '청주 숲속펜션님이 메시지를 보냈습니다: 안녕하세요',
            'isRead': false, 'createdAt': DateTime.now().toIso8601String().substring(0, 19), 'targetType': 'CHAT_ROOM', 'targetId': 300,
          };
      ApiService.incomingNotifs.add(ApiService.notifFromServer(msg(901)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('새 메시지가 도착했어요'), findsNothing);
      await settle(tester, const Duration(seconds: 6)); // 배너 타이머가 있었다면 끝나게
      await tab(tester, '홈');
      ApiService.incomingNotifs.add(ApiService.notifFromServer(msg(902)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('새 메시지가 도착했어요'), findsOneWidget); // 다른 탭이면 알려 준다
      await settle(tester, const Duration(seconds: 6));
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  // 서버의 AI 픽 알림에는 이동 대상이 없다 — 누르면 아무 일도 없던 막다른 길 대신 맞는 요청 보드로
  // 앱을 켜 둔 사이 올라온 손님 요청이 탐색 탭에 들어가면 보여야 한다 (전에는 처음 받은 목록만 썼다)
  testWidgets('사장님: 로그인 뒤 올라온 새 요청이 탐색 탭에 보인다', (tester) async {
    setUpQaView(tester, folder: 'real_flow_host');
    final server = FakeBackend(asHost: true);
    await http.runWithClient(() async {
      await _login(tester);
      await settle(tester, const Duration(seconds: 2));
      // 사장님이 홈을 보는 사이 손님이 새 요청을 올렸다
      server.createdPost = {
        'postId': 101, 'userId': FakeBackend.guestId, 'userName': '손님', 'title': '30명 워크숍 펜션 급구', 'content': '세미나실 필요',
        'region': '충북 청주', 'startDate': DateTime.now().add(const Duration(days: 20)).toIso8601String().substring(0, 10),
        'endDate': DateTime.now().add(const Duration(days: 21)).toIso8601String().substring(0, 10),
        'headcount': 30, 'budget': 1500000, 'category': 'PENSION', 'status': 'RECRUITING', 'createdAt': DateTime.now().toIso8601String().substring(0, 19),
      };
      await tab(tester, '탐색');
      await settle(tester, const Duration(seconds: 2));
      await tapText(tester, '요청 보드');
      await settle(tester);
      await shot(tester, '12_new_request_on_visit');
      expect(find.text('30명 워크숍 펜션 급구'), findsOneWidget);
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  testWidgets('사장님: 새 요청 알림 키워드 추가가 서버에 저장된다', (tester) async {
    setUpQaView(tester, folder: 'real_flow_host');
    final server = FakeBackend(asHost: true);
    await http.runWithClient(() async {
      await _login(tester);
      await settle(tester, const Duration(seconds: 2));
      await tab(tester, '마이');
      await settle(tester);
      await tester.scrollUntilVisible(find.text('새 요청 알림 키워드'), 300, scrollable: find.byType(Scrollable).first);
      await tapText(tester, '새 요청 알림 키워드');
      await settle(tester, const Duration(seconds: 2));
      expect(find.text('리뷰 알림'), findsOneWidget, reason: '사장님에겐 내 서비스 리뷰 알림이 보인다');
      final keyword = find.widgetWithText(TextField, '예) 워크숍, 바비큐, 청주');
      await tester.ensureVisible(keyword);
      await settle(tester);
      await tester.enterText(keyword, '바비큐');
      await settle(tester);
      await tapText(tester, '추가', contains: false);
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '13_keyword_added');
      expect(server.requests, contains('POST /keyword-alerts'));
      expect(find.text('바비큐'), findsWidgets);
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  // 실시간 알림(새 요청)이 오면 배너만이 아니라 보고 있는 홈의 숫자도 바뀐다
  testWidgets('사장님: 키워드 새 요청 알림이 오면 홈의 맞는 새 요청 수가 바로 늘어난다', (tester) async {
    setUpQaView(tester, folder: 'real_flow_host');
    final server = FakeBackend(asHost: true);
    await http.runWithClient(() async {
      await _login(tester);
      await settle(tester, const Duration(seconds: 2));
      expect(find.text('1'), findsWidgets); // 맞는 새 요청 1건
      server.createdPost = {
        'postId': 101, 'userId': FakeBackend.guestId, 'userName': '손님', 'title': '30명 워크숍 펜션 급구', 'content': '세미나실 필요',
        'region': '충북 청주', 'startDate': DateTime.now().add(const Duration(days: 20)).toIso8601String().substring(0, 10),
        'endDate': DateTime.now().add(const Duration(days: 21)).toIso8601String().substring(0, 10),
        'headcount': 30, 'budget': 1500000, 'category': 'PENSION', 'status': 'RECRUITING', 'createdAt': DateTime.now().toIso8601String().substring(0, 19),
      };
      ApiService.incomingNotifs.add(ApiService.notifFromServer({
        'notificationId': 950, 'type': 'KEYWORD_POST_MATCHED', 'message': "'펜션' 키워드에 맞는 새 요청이 올라왔어요", 'isRead': false,
        'createdAt': DateTime.now().toIso8601String().substring(0, 19), 'targetType': 'POST', 'targetId': 101,
      }));
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '13_home_after_keyword_notif');
      final tile = find.ancestor(of: find.text('맞는 새 요청'), matching: find.byType(Column)).first;
      expect(find.descendant(of: tile, matching: find.text('2')), findsOneWidget);
      await settle(tester, const Duration(seconds: 6));
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  // 서버는 이용일이 지난 요청도 RECRUITING으로 둔다 — 운영 서버에서 사장님 "맞는 요청" 맨 위에 마감 카드가
  // "첫 제안을 보내보세요"와 함께 나오고 시연할 요청이 아래로 밀렸다
  testWidgets('사장님: 이용일이 지난 요청은 맞는 새 요청으로 세지 않고 목록 맨 아래에 마감으로 보인다', (tester) async {
    setUpQaView(tester, folder: 'real_flow_host');
    final server = FakeBackend(asHost: true);
    final past = DateTime.now().subtract(const Duration(days: 10)).toIso8601String().substring(0, 10);
    server.createdPost = {
      'postId': 101, 'userId': FakeBackend.guestId, 'userName': '손님', 'title': '지난달 펜션 요청', 'content': '바비큐',
      'region': '충북 청주', 'startDate': past, 'endDate': past,
      'headcount': 20, 'budget': 1000000, 'category': 'PENSION', 'status': 'RECRUITING', 'createdAt': DateTime.now().toIso8601String().substring(0, 19),
    };
    await http.runWithClient(() async {
      await _login(tester);
      await settle(tester, const Duration(seconds: 2));
      final tile = find.ancestor(of: find.text('맞는 새 요청'), matching: find.byType(Column)).first;
      expect(find.descendant(of: tile, matching: find.text('1')), findsOneWidget); // 지난 요청은 세지 않는다
      await tab(tester, '탐색');
      await tapText(tester, '요청 보드');
      await settle(tester);
      expect(find.text('내 서비스에 맞는 요청 1건'), findsOneWidget);
      await tapText(tester, '모아 보기'); // 맞는 요청만 — 지난 요청은 빠진다
      await settle(tester);
      expect(findTextLoose('지난달 펜션 요청'), findsNothing);
      await tapText(tester, '전체 보기'); // 전체 요청
      await settle(tester);
      await shot(tester, '14_expired_request_last');
      final open = tester.getTopLeft(findTextLoose('20명 펜션 찾아요').first).dy;
      final expired = tester.getTopLeft(findTextLoose('지난달 펜션 요청').first).dy;
      expect(expired, greaterThan(open), reason: '서버 목록에서는 먼저 왔지만 마감은 맨 아래');
      expect(find.text('제안 없이 마감됐어요'), findsOneWidget); // 마감 카드에 "첫 제안을 보내보세요"를 권하지 않는다
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  // 거절된 견적은 목록에서 빠지지만, 사장님에게 "견적 보내기"가 다시 나오면 안 된다(서버가 두 번째 견적을 거절)
  testWidgets('사장님: 거절된 견적의 요청은 다시 견적 보내기가 아니라 거절됐다고 보인다', (tester) async {
    setUpQaView(tester, folder: 'real_flow_host');
    final server = FakeBackend(asHost: true)..markHostQuoteRejected();
    await http.runWithClient(() async {
      await _login(tester);
      await settle(tester, const Duration(seconds: 2));
      expect(find.text('사장님 현황'), findsOneWidget);
      await tab(tester, '탐색');
      await tapText(tester, '요청 보드');
      await settle(tester);
      expect(find.text('내 서비스에 맞는 요청 0건'), findsOneWidget); // 거절당한 글은 "맞는 새 요청"으로 세지 않는다
      await tapText(tester, '20명 펜션 찾아요');
      await settle(tester);
      await shot(tester, '11_rejected_quote_post');
      expect(find.text('보낸 견적이 거절됐어요'), findsOneWidget);
      expect(find.text('이 요청에 견적 보내기'), findsNothing);
      expect(server.requests.where((r) => r == 'POST /quotes'), isEmpty);
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  // 손님이 마감한 요청에 보낸 견적 — 서버는 PENDING으로 두지만 "답변 대기"로 보이면 오지 않을 답을 기다린다
  testWidgets('사장님: 마감된 요청에 보낸 견적은 "답변 대기"가 아니라 "요청 마감"', (tester) async {
    setUpQaView(tester, folder: 'real_flow_host');
    final server = FakeBackend(asHost: true)..markPostClosedWithHostQuotePending();
    await http.runWithClient(() async {
      await _login(tester);
      await settle(tester, const Duration(seconds: 2));
      await tab(tester, '마이');
      await settle(tester);
      await tapText(tester, '내가 보낸 견적');
      await settle(tester);
      await shot(tester, '15_sent_quote_closed_post');
      expect(find.text('요청 마감'), findsOneWidget);
      expect(find.text('답변 대기'), findsNothing);
      expect(find.text('수정'), findsNothing); // 마감된 요청의 견적은 고칠 일이 없다
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  // 견적 수락 알림 → 마감된 요청 상세. 수락됐다는 사실과 다음 할 일(받은 예약)이 보여야 한다
  // 견적 수락으로 생긴 예약 — 사장님도 손님에게 연락할 수 있어야 한다 (손님 카드에는 "사장님과 채팅"이 있다)
  testWidgets('사장님: 받은 예약의 견적 수락 예약 → 손님과 채팅', (tester) async {
    setUpQaView(tester, folder: 'real_flow_host');
    final server = FakeBackend(asHost: true)..markHostQuoteAccepted();
    await http.runWithClient(() async {
      await _login(tester);
      await settle(tester, const Duration(seconds: 2));
      await tab(tester, '마이');
      await settle(tester);
      expect(await tapText(tester, '받은 예약 요청'), isTrue);
      await settle(tester, const Duration(seconds: 2));
      await tester.scrollUntilVisible(find.text('손님과 채팅'), 300, scrollable: find.byType(Scrollable).first);
      await shot(tester, '16_host_reservation_quote');
      expect(find.text('견적 수락으로 생긴 예약'), findsOneWidget);
      expect(await tapText(tester, '손님과 채팅'), isTrue);
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '17_host_chat_from_reservation');
      expect(find.byType(TextField), findsWidgets); // 채팅방 입력창
      expect(find.text('20명 펜션 찾아요'), findsWidgets);
      expect(server.requests, contains('GET /chatrooms'));
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  testWidgets('사장님: 견적 수락 알림 → 수락됐어요 → 받은 예약', (tester) async {
    setUpQaView(tester, folder: 'real_flow_host');
    final server = FakeBackend(asHost: true)..markHostQuoteAccepted();
    await http.runWithClient(() async {
      await _login(tester);
      await settle(tester, const Duration(seconds: 2));
      expect(await tapIcon(tester, Icons.notifications_none_rounded) || await tapIcon(tester, Icons.notifications_rounded), isTrue);
      await settle(tester);
      expect(await tapText(tester, '견적이 수락됐어요'), isTrue);
      await settle(tester);
      await shot(tester, '09_quote_accepted_post');
      expect(find.text('수락됐어요 · 받은 예약 보기'), findsOneWidget);
      expect(await tapText(tester, '수락됐어요 · 받은 예약 보기'), isTrue);
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '10_to_host_reservations');
      expect(find.text('받은 예약 요청'), findsWidgets);
      expect(server.requests, contains('GET /reservations/host/me'));
      // 받은 예약에서 뒤로 → 마이 첫 화면이 아니라 알림을 열었던 탭으로 돌아간다 (팀 테스트 11/11)
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('받은 예약 요청'), findsNothing);
      expect(find.text('내가 보낸 견적'), findsNothing);
      // 내가 보낸 견적에서도 수락됨 → 받은 예약으로 이어진다
      await tab(tester, '마이');
      expect(await tapText(tester, '내가 보낸 견적'), isTrue);
      await settle(tester);
      await shot(tester, '10b_sent_quotes_accepted');
      expect(find.text('수락됨'), findsOneWidget);
      expect(await tapText(tester, '받은 예약 보기'), isTrue);
      await settle(tester, const Duration(seconds: 2));
      expect(find.text('받은 예약 요청'), findsWidgets);
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  testWidgets('사장님: AI 픽 알림을 누르면 내 서비스에 맞는 요청 보드로 간다', (tester) async {
    setUpQaView(tester, folder: 'real_flow_host');
    final server = FakeBackend(asHost: true);
    await http.runWithClient(() async {
      await _login(tester);
      await settle(tester, const Duration(seconds: 2));
      expect(await tapIcon(tester, Icons.notifications_none_rounded) || await tapIcon(tester, Icons.notifications_rounded), isTrue);
      await settle(tester);
      await shot(tester, '07_host_notifs');
      expect(await tapText(tester, '기다려요'), isTrue); // "손님이 ○○님을 기다려요!"
      await settle(tester);
      await shot(tester, '08_aipick_notif_to_board');
      expect(find.text('전체 보기'), findsOneWidget); // 내 서비스에 맞는 요청 모아 보기
      expect(find.text('20명 펜션 찾아요'), findsOneWidget);
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  // "나중에"로 닫아도 요청 상세가 수락한 제안과 다음 할 일(예약 내역)을 보여주고, 목록은 "수락함"
  testWidgets('제안 수락 → 나중에 → 요청 상세에 수락함과 예약 내역 보기', (tester) async {
    setUpQaView(tester, folder: 'real_flow');
    final server = FakeBackend();
    await http.runWithClient(() async {
      await _login(tester);
      await tab(tester, '탐색');
      await tapText(tester, '요청 보드');
      await settle(tester);
      await tapText(tester, '20명 펜션 찾아요');
      await settle(tester);
      await tapText(tester, '최저가 수락');
      await settle(tester);
      await tapText(tester, '제안 수락 ✓');
      await settle(tester, const Duration(seconds: 2));
      expect(await tapText(tester, '나중에'), isTrue);
      await settle(tester);
      // "나중에"는 목록으로 돌아간다 — 다시 연다
      await tapText(tester, '20명 펜션 찾아요');
      await settle(tester);
      await shot(tester, '04d_accepted_post');
      expect(find.text('수락함'), findsWidgets); // 상단 상태와 수락한 제안 카드
      expect(find.text('예약 내역 보기'), findsOneWidget);
      expect(await tapText(tester, '예약 내역 보기'), isTrue);
      await settle(tester, const Duration(seconds: 2));
      expect(find.text('결제 대기'), findsOneWidget);
      expect(server.requests, contains('GET /reservations/me'));
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);

  // 수락 다음 할 일은 결제 — 수락 완료 창에서 바로 예약 내역(결제)으로 간다
  testWidgets('제안 수락 → 결제하러 가기 → 결제 화면 (닫으면 예약 내역)', (tester) async {
    setUpQaView(tester, folder: 'real_flow');
    final server = FakeBackend();
    await http.runWithClient(() async {
      await _login(tester);
      await tab(tester, '탐색');
      await tapText(tester, '요청 보드');
      await settle(tester);
      await tapText(tester, '20명 펜션 찾아요');
      await settle(tester);
      await tapText(tester, '최저가 수락');
      await settle(tester);
      await tapText(tester, '제안 수락 ✓');
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '04b_accepted_dialog');
      expect(await tapText(tester, '결제하러 가기'), isTrue);
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '04c_checkout');
      // 예약 목록에서 한 번 더 찾지 않게 그 예약의 결제 화면이 바로 열린다
      expect(find.text('카카오페이'), findsOneWidget);
      expect(find.text('20명 펜션 찾아요'), findsOneWidget);
      await back(tester);
      await settle(tester);
      await shot(tester, '04d_reservations');
      expect(find.text('예약 내역'), findsWidgets);
      expect(find.text('결제 대기'), findsOneWidget); // 수락했지만 결제 전 — '확정'으로 보이면 헷갈린다
      expect(find.text('결제하기'), findsOneWidget);
      expect(server.requests, contains('GET /reservations/me'));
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
      expect(findTextLoose('홈 정보를 불러오지 못했어요. 잠시 후 다시 시도해주세요.'), findsOneWidget); // 서버 원문 대신 앱 말투
      // 진행 중 칸도 "0 · 첫 조건 올리기"가 아니라 못 불러왔다고 보인다 (이미 요청한 사람에게 요청이 사라진 것처럼 보이지 않게)
      // 작은 화면에서는 아래라 보일 때까지 내린다
      await tester.scrollUntilVisible(find.text('진행 상황을 불러오지 못했어요'), 150, scrollable: find.byType(Scrollable).first);
      expect(find.text('진행 상황을 불러오지 못했어요'), findsOneWidget);
      expect(find.text('첫 조건 올리고 제안 받기'), findsNothing);
      expect(find.text('아직 올라온 요청이 없어요'), findsNothing);
      await tester.scrollUntilVisible(find.text('요청을 불러오지 못했어요'), 150, scrollable: find.byType(Scrollable).first);
      expect(find.text('요청을 불러오지 못했어요'), findsOneWidget);
      await tab(tester, '채팅');
      await settle(tester);
      await shot(tester, '11_chat_failed');
      expect(findTextLoose('홈 정보를'), findsNothing); // 탭을 옮기면 홈 안내는 닫힌다 (채팅은 자체 오류 안내가 있다)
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

  // 손님이 마음에 안 드는 제안을 거절 — 전에는 ✕ 아이콘(이름 "닫기")뿐이라 거절인지 알기 어려웠다
  testWidgets('손님: 제안 거절 → 서버에 거절, 카드가 사라진다', (tester) async {
    setUpQaView(tester, folder: 'real_flow_reject');
    final server = FakeBackend();
    await http.runWithClient(() async {
      await _login(tester);
      await tab(tester, '탐색');
      await tapText(tester, '요청 보드');
      await settle(tester);
      await tapText(tester, '20명 펜션 찾아요');
      await settle(tester);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -700), warnIfMissed: false);
      await settle(tester);
      expect(find.text('사장님'), findsNothing); // 제안 카드에 "사장님" 배지를 빼고 이름에 자리를 줬다
      expect(await tapText(tester, '거절', contains: false), isTrue);
      await settle(tester);
      await shot(tester, '01_reject_dialog');
      expect(find.textContaining('사장님께 거절 알림이 가고'), findsOneWidget);
      await tapText(tester, '거절하기');
      await settle(tester);
      await shot(tester, '02_rejected');
      expect(server.requests, contains('PATCH /quotes/200/reject'));
      expect(find.text('₩800,000'), findsNothing); // 거절한 제안 카드·최저가 버튼이 사라진다
      expect(find.text('청주 숲속 펜션'), findsNothing); // 방금 거절한 사장님을 "기다리는 동안 둘러보기"에 다시 추천하지 않는다
      // 홈 진행 카드도 바로 "제안 0개" 상태로 (전에는 제안 수가 그대로 남았다)
      await back(tester);
      await tab(tester, '홈');
      await settle(tester);
      await shot(tester, '03_home_after_reject');
      expect(findTextLoose('제안 1개'), findsNothing);
      await scrollShot(tester, '04_home_matches', by: 700);
      expect(find.text('내 요청에 맞는 곳'), findsNothing); // 거절한 사장님만 맞던 요청이라 맞춤 추천 대신 일반 목록이 나온다
      expect(qaErrors, isEmpty);
      await _finish(tester);
    }, () => server.client);
  }, skip: skip);
}
