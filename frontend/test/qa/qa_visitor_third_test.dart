// 전시 관람객 투어 3(11/14) — 투어에서 아직 안 본 곳: 바로 예약 결제 뒤 취소·환불, 알림 화면, 찜 목록, 사장님 받은 리뷰·보낸 견적
// flutter test test/qa/qa_visitor_third_test.dart --dart-define=MOCK_MODE=true   (결과: build/qa/visitor_third/)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'qa_firstuse_kit.dart';
import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('관람객: 바로 예약 → 취소·환불, 알림, 찜, 사장님 리뷰·견적', (tester) async {
    setUpQaView(tester, folder: 'visitor_third');
    try {
      await startLoggedIn(tester);

      // ① 탐색 → 서비스 → 찜 → 바로 예약 → 결제
      await tab(tester, '탐색');
      await look(tester, 't01_explore');
      await tapText(tester, '속리산 숲속 풀빌라');
      await settle(tester);
      await look(tester, 't02_detail');
      await scrollShot(tester, 't02b_detail_scrolled', by: 900);
      await scrollToTop(tester);
      await tapIcon(tester, Icons.favorite_border, last: true);
      await settle(tester);
      await look(tester, 't03_wished');
      if (await tapText(tester, '예약하기', contains: false)) {
        await tapText(tester, '날짜를 선택해주세요');
        await pickOvernightRange(tester);
        await tapText(tester, '저장');
        await look(tester, 't04_booking_sheet');
        await tapText(tester, '예약하고 결제하기');
        await settle(tester, const Duration(seconds: 2));
        await tapText(tester, '카카오페이');
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -900), warnIfMissed: false);
        await tapText(tester, '주문 내용을 확인했으며');
        await tapText(tester, '결제', last: true);
        await settle(tester, const Duration(seconds: 3));
        await look(tester, 't05_after_pay');
        await tapText(tester, '확인', contains: false, last: true);
        await settle(tester, const Duration(seconds: 2));
        await look(tester, 't06_back_on_detail');
      }
      for (var i = 0; i < 3 && find.text('홈').evaluate().isEmpty; i++) {
        await back(tester);
      }

      // ② 마이 → 예약 내역 → 취소(환불 안내)
      await tab(tester, '마이');
      await look(tester, 't10_my');
      await tapText(tester, '예약 내역');
      await settle(tester);
      await look(tester, 't11_reservations');
      // Q309 — 바로 예약하고 결제 전이면 "대기중"이 아니라 결제 대기
      expect(find.text('대기중'), findsNothing);
      if (await tapText(tester, '예약 취소')) {
        await settle(tester);
        await look(tester, 't12_cancel_sheet');
        await scrollShot(tester, 't12b_cancel_sheet_scrolled', by: 500);
        // 확인 버튼 후보
        for (final label in ['취소하기', '예약 취소하기', '취소할게요']) {
          if (find.text(label).evaluate().isNotEmpty) {
            await tapText(tester, label, contains: false, last: true);
            break;
          }
        }
        await settle(tester, const Duration(seconds: 2));
        await look(tester, 't13_after_cancel');
      }
      await back(tester);

      // ③ 찜 목록
      await tapText(tester, '찜 목록');
      await settle(tester);
      await look(tester, 't14_wishlist');
      await back(tester);

      // ④ 알림 화면
      await tab(tester, '홈');
      await scrollToTop(tester);
      await tapIcon(tester, Icons.notifications_none_rounded);
      await settle(tester);
      await look(tester, 't20_notifications');
      // Q308 — 손님 모드에선 사장님이 받는 알림(내 서비스 리뷰·키워드 요청)을 접고 한 줄로 알린다
      expect(findTextLoose('새 리뷰가 달렸어요'), findsNothing);
      expect(findTextLoose('사장님 알림 2개'), findsOneWidget);
      await tapText(tester, '사장님 모드로');
      await settle(tester);
      await look(tester, 't21_notifications_host');
      expect(findTextLoose('새 리뷰가 달렸어요'), findsOneWidget);
      expect(findTextLoose('손님 알림 1개'), findsOneWidget);
      await tapText(tester, '손님 모드로');
      await settle(tester);
      await back(tester);

      // ⑤ 사장님 모드 — 받은 리뷰, 내가 보낸 견적(수정)
      await switchMode(tester, toHost: true);
      await tab(tester, '마이');
      await look(tester, 't30_host_my');
      await tapText(tester, '받은 리뷰');
      await settle(tester);
      await look(tester, 't31_host_reviews');
      await back(tester);
      await tapText(tester, '내가 보낸 견적');
      await settle(tester);
      await look(tester, 't32_host_quotes');
      if (await tapText(tester, '수정')) {
        await settle(tester);
        await look(tester, 't33_quote_edit');
        await back(tester);
      }
      await back(tester);
      await tapText(tester, '내 서비스 관리');
      await settle(tester);
      await look(tester, 't34_host_services');
    } finally {
      writeQaReport();
    }
  });
}
