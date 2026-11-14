// 전시 관람객 투어(11/14) — 시연 계정 하나로 손님(AI 픽 → 내 요청 제안 수락 → 결제)을 끝까지 쓰고, 같은 폰에서 사장님 모드로 바꿔 견적을 보낸다
// flutter test test/qa/qa_visitor_tour_test.dart --dart-define=MOCK_MODE=true   (결과: build/qa/visitor/)
import 'package:flutter_test/flutter_test.dart';

import 'qa_firstuse_kit.dart';
import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('관람객: 시연 계정 → 손님 끝까지 → 사장님 모드 견적', (tester) async {
    setUpQaView(tester, folder: 'visitor');
    try {
      await startLoggedIn(tester);
      await look(tester, 'v01_home');
      await scrollShot(tester, 'v02_home_scrolled', by: 700);
      await scrollToTop(tester);

      // AI 픽 — 전시의 첫 장면
      await tab(tester, 'AI픽');
      await look(tester, 'v03_aipick');
      await typeInto(tester, '다음 달 대학 동아리 MT 30명, 청주 근처 펜션, 1인 5만원 이하');
      await look(tester, 'v04_aipick_typed');
      for (final t in ['AI 매칭 시작하기']) {
        if (await tapText(tester, t, last: true)) break;
      }
      await settle(tester, const Duration(seconds: 4));
      await look(tester, 'v05_aipick_result');
      await tapText(tester, '선택한 사장님에게 알림 보내기');
      await settle(tester, const Duration(seconds: 3));
      await look(tester, 'v06_aipick_sent');
      for (var i = 0; i < 3 && find.text('홈').evaluate().isEmpty; i++) {
        if (!await tapText(tester, '확인', contains: false, last: true) && !await tapText(tester, '닫기', last: true)) await back(tester);
        await look(tester, 'v06_aipick_after_$i');
      }

      // 홈 → 제안이 온 내 요청 → 수락 → 결제
      await tab(tester, '홈');
      await look(tester, 'v07_home_again');
      await scrollToTop(tester);
      await tapText(tester, '비교하고 고르기');
      await look(tester, 'v08_post_detail');
      await scrollShot(tester, 'v09_post_detail_bids', by: 600);
      await tapText(tester, '수락하기');
      await look(tester, 'v10_accept_sheet');
      await tapText(tester, '제안 수락');
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'v11_accepted');
      await tapText(tester, '결제하러 가기');
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'v12_checkout');
      await tapText(tester, '모두 동의');
      await scrollToTop(tester);
      await tapText(tester, '카카오페이');
      await tapText(tester, '결제', last: true);
      await settle(tester, const Duration(seconds: 4));
      await look(tester, 'v13_after_pay');
      await tapText(tester, '확인', contains: false, last: true);
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'v14_after_receipt');

      // 같은 폰에서 사장님 모드로
      await tab(tester, '홈');
      await scrollToTop(tester);
      await switchMode(tester, toHost: true);
      await look(tester, 'v15_host_home');
      await scrollShot(tester, 'v16_host_home_scrolled', by: 700);
      await scrollToTop(tester);
      await tab(tester, '요청 보드');
      await look(tester, 'v17_host_board');
      // Q304 — 사장님 모드 요청 보드에 손님용 버튼·탭이 섞이지 않는다
      expect(find.text('조건 올리기'), findsNothing);
      expect(find.text('서비스 예약'), findsNothing);
      // 남의 요청 하나 열어 견적
      await tapText(tester, '단체 숙소 및 바비큐 제안 요청');
      await look(tester, 'v18_host_post_or_sheet');
      await scrollShot(tester, 'v19_host_sheet_more', by: 500);
      await tapText(tester, '이 요청에 견적 보내기');
      await tapText(tester, '예산 -5%');
      await tapText(tester, '기본 문구 넣기');
      await look(tester, 'v19b_host_sheet_filled');
      await tapText(tester, '제출하기', last: true);
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'v20_host_sent');
      await tapText(tester, '채팅방 열기');
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'v20b_host_room');
      await back(tester);
      await tab(tester, '채팅');
      await look(tester, 'v21_host_chat');
      // Q304 — 사장님 모드 채팅은 견적 보낸 손님 방만, 손님으로 나눈 대화는 한 줄 안내로
      expect(find.text('김민준'), findsOneWidget, reason: '견적을 보내면 그 손님과의 방이 생긴다');
      expect(find.text('의림지황토'), findsNothing);
      expect(findTextLoose('손님 모드에서 보여요'), findsOneWidget);
      await tab(tester, '마이');
      await look(tester, 'v22_host_my');
      expect(find.text('예약 내역'), findsNothing, reason: '모드를 바꾸면 손님 예약 내역 화면이 닫히고, 사장님 마이에는 보관함이 없다');
      expect(find.text('내 서비스 관리'), findsOneWidget);
      // 다시 손님으로
      await tab(tester, '홈');
      await scrollToTop(tester);
      await switchMode(tester, toHost: false);
      await look(tester, 'v23_back_to_guest');
    } finally {
      writeQaReport();
    }
  });
}
