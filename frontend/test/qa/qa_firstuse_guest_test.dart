// 처음 보는 테스터의 사용성 투어(11/14) — 새 손님이 조건을 올리고 제안을 비교해 수락·결제하고, 고르지 않은 제안 방과 홈을 확인한다
// flutter test test/qa/qa_firstuse_guest_test.dart --dart-define=MOCK_MODE=true   (결과: build/qa/firstuse_*/)
import 'package:flutter_test/flutter_test.dart';

import 'qa_firstuse_kit.dart';
import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('처음 손님: 가입 → 조건 올리기 → 제안 비교 → 예약', (tester) async {
    setUpQaView(tester, folder: 'firstuse_guest');
    try {
      await signUpNew(tester);
      await scrollShot(tester, 'g09_home_new_scrolled');
      await scrollToTop(tester);

      // 홈에서 첫 요청 — 새 사용자라면 큰 입구가 있어야 한다
      if (!await tapText(tester, '첫 조건 올리고')) {
        await tab(tester, '탐색');
        await tapText(tester, '조건 올리기');
      }
      await look(tester, 'g10_category_sheet');
      await tapText(tester, '펜션', last: true);
      await settle(tester);
      await look(tester, 'g11_form');
      await scrollShot(tester, 'g12_form_mid', by: 600);
      await scrollShot(tester, 'g13_form_bottom', by: 900);
      // 날짜 없이 바로 제출해 본다
      await tapText(tester, '사장님들께 제안 요청하기');
      await look(tester, 'g14_form_validation');
      await tapText(tester, '날짜를 선택해주세요');
      await look(tester, 'g15_datepicker');
      if (!await tapText(tester, '확인', contains: false)) await tapText(tester, 'OK', contains: false);
      await tapText(tester, '사장님들께 제안 요청하기');
      await settle(tester, const Duration(seconds: 3));
      await look(tester, 'g16_after_submit');
      await settle(tester, const Duration(seconds: 6));
      await look(tester, 'g17_after_wait');
      // 닫기 버튼이 있으면
      for (final t in ['확인', '닫기', '좋아요']) {
        if (find.text(t).evaluate().isNotEmpty) {
          await tapText(tester, t, contains: false);
          break;
        }
      }
      await look(tester, 'g18_home_after_post');
      await settle(tester, const Duration(seconds: 8));
      await look(tester, 'g19_home_after_quotes');

      // 제안 비교
      await tapText(tester, '비교하고 고르기');
      await look(tester, 'g20_post_detail');
      await scrollShot(tester, 'g21_post_detail_bids', by: 600);
      await scrollShot(tester, 'g22_post_detail_bottom', by: 900);
      // 최저가가 아닌 제안의 "서비스 보기"로 사장님 정보를 본다
      if (await tapText(tester, '서비스 보기')) {
        await look(tester, 'g23_service_from_bid');
        await back(tester);
      }
      await tapText(tester, '수락하기');
      await look(tester, 'g24_accept_sheet');
      await tapText(tester, '제안 수락');
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'g25_accepted');
      await tapText(tester, '결제하러 가기');
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'g26_checkout');
      await scrollShot(tester, 'g27_checkout_bottom', by: 900);
      await tapText(tester, '결제하기', last: true);
      await look(tester, 'g28_checkout_no_agree');
      await tapText(tester, '모두 동의');
      await scrollToTop(tester);
      await tapText(tester, '카카오페이');
      await look(tester, 'g28b_checkout_ready');
      await tapText(tester, '로 ₩840,000 결제', last: true);
      await settle(tester, const Duration(seconds: 4));
      await look(tester, 'g29_after_pay');
      await scrollShot(tester, 'g30_after_pay_scrolled', by: 600);
      await tapText(tester, '확인', contains: false, last: true);
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'g31_after_receipt');

      // 마이 → 예약 내역
      await tab(tester, '마이');
      await look(tester, 'g32_my');
      await scrollShot(tester, 'g33_my_scrolled', by: 700);
      await scrollToTop(tester);
      if (await tapText(tester, '예약 내역')) {
        await look(tester, 'g34_my_reservations');
        await back(tester);
      }
      // 채팅
      await tab(tester, '채팅');
      await look(tester, 'g35_chat_list');
      if (await tapText(tester, '속리산힐링')) {
        await look(tester, 'g36_chat_room_accepted');
        await back(tester);
      }
      // 이미 다른 제안을 수락한 요청 — 고르지 않은 사장님 방
      if (await tapText(tester, '의림지황토')) {
        await look(tester, 'g37_chat_room_other');
        if (find.text('확인').evaluate().isNotEmpty) await tapText(tester, '확인', contains: false);
        await look(tester, 'g38_chat_room_other_card');
        // Q285 — 이미 다른 제안을 수락·결제한 요청에서 이 제안을 또 수락할 수 있으면 안 된다
        expect(find.text('제안 수락 ✓'), findsNothing);
        expect(find.text('마감된 요청'), findsOneWidget);
        await back(tester); // 시트
        await back(tester); // 방
      }
      expect(find.textContaining('마감 ₩970,000'), findsOneWidget);
      // 홈으로 돌아와 진행 상황
      await tab(tester, '홈');
      await look(tester, 'g39_home_after_booking');
      // Q286 — 결제를 마쳤으면 홈에 결제하기가 남지 않는다
      expect(find.textContaining('결제하기'), findsNothing);
      await scrollShot(tester, 'g40_home_after_booking_scrolled', by: 600);
    } finally {
      writeQaReport();
    }
  });
}
