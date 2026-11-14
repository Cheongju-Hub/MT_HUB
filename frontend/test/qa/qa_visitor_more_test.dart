// 전시 관람객 투어 이어서(11/14) — 투어에서 아직 안 본 흐름: AI 픽 알림 뒤, 결제 뒤 리뷰, 사장님 예약 확정·채팅 답장
// flutter test test/qa/qa_visitor_more_test.dart --dart-define=MOCK_MODE=true   (결과: build/qa/visitor_more/)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'qa_firstuse_kit.dart';
import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('관람객: AI 픽 알림 뒤 → 결제 뒤 리뷰 → 사장님 예약 확정·채팅 답장', (tester) async {
    setUpQaView(tester, folder: 'visitor_more');
    try {
      await startLoggedIn(tester);

      // ① AI 픽 "알림 보냈어요" 뒤 — 관람객은 다음에 뭘 하나
      await tab(tester, 'AI픽');
      await typeInto(tester, '다음 달 대학 동아리 MT 30명, 청주 근처 펜션, 1인 5만원 이하');
      await tapText(tester, 'AI 매칭 시작하기', last: true);
      await settle(tester, const Duration(seconds: 4));
      await tapText(tester, '선택한 사장님에게 알림 보내기');
      await settle(tester, const Duration(seconds: 3));
      await look(tester, 'm01_aipick_sent');
      await settle(tester, const Duration(seconds: 5)); // Mock 사장님 알림 흉내가 지나가게
      await tapText(tester, '요청도 올려서 제안 더 받기');
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'm02_more_offers_form');
      await scrollShot(tester, 'm02b_more_offers_form_scrolled', by: 700);
      await scrollToTop(tester);
      if (await tapText(tester, '날짜를 선택해주세요')) await tapText(tester, '확인', contains: false);
      await tapText(tester, '사장님들께 제안 요청하기');
      await settle(tester, const Duration(seconds: 3));
      await look(tester, 'm02c_more_offers_posted');
      // Q305 — AI 픽에서 이미 알린 곳을 또 보내라고 권하지 않는다
      expect(findTextLoose('AI 픽으로 3곳엔 이미 알렸어요'), findsOneWidget);
      if (find.text('좋아요').evaluate().isNotEmpty) await tapText(tester, '좋아요', contains: false);
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'm02d_more_offers_after');
      for (var i = 0; i < 3 && find.text('홈').evaluate().isEmpty; i++) {
        await back(tester);
      }

      // ② 결제 뒤 리뷰 — 홈 → 내 요청 → 수락 → 결제 → 예약 내역에서 리뷰
      await tab(tester, '홈');
      await scrollToTop(tester);
      await tapText(tester, '비교하고 고르기');
      await tapText(tester, '수락하기');
      await tapText(tester, '제안 수락');
      await settle(tester, const Duration(seconds: 2));
      await tapText(tester, '결제하러 가기');
      await settle(tester, const Duration(seconds: 2));
      await tapText(tester, '모두 동의');
      await scrollToTop(tester);
      await tapText(tester, '카카오페이');
      await tapText(tester, '결제', last: true);
      await settle(tester, const Duration(seconds: 4));
      await look(tester, 'm03_after_pay');
      await tapText(tester, '확인', contains: false, last: true);
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'm04_after_receipt');
      await tab(tester, '마이');
      await look(tester, 'm05_my');
      await tapText(tester, '예약 내역');
      await settle(tester);
      await look(tester, 'm06_reservations');
      // Q306 — 결제했지만 이용 전이면 리뷰 버튼 대신 언제부터 쓸 수 있는지
      expect(findTextLoose('이용이 끝나면 여기서 리뷰를 쓸 수 있어요'), findsWidgets);
      await back(tester);
      await back(tester);

      // ③ 사장님 모드 — 받은 예약 확정, 채팅 답장
      await tab(tester, '홈');
      await scrollToTop(tester);
      await switchMode(tester, toHost: true);
      await look(tester, 'm10_host_home');
      await scrollShot(tester, 'm11_host_home_scrolled', by: 700);
      await scrollToTop(tester);
      await tab(tester, '마이');
      await tapText(tester, '받은 예약');
      await settle(tester);
      await look(tester, 'm12_host_reservations');
      await tapText(tester, '예약 확정하기');
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'm13_after_confirm');
      await settle(tester, const Duration(seconds: 3));
      await look(tester, 'm14_after_confirm_later');
      await back(tester);
      // 견적을 하나 보내 손님 방을 만든 뒤 답장
      await tab(tester, '요청 보드');
      await tapText(tester, '단체 숙소 및 바비큐 제안 요청');
      await tapText(tester, '이 요청에 견적 보내기');
      await tapText(tester, '예산 -5%');
      await tapText(tester, '기본 문구 넣기');
      await tapText(tester, '제출하기', last: true);
      await settle(tester, const Duration(seconds: 2));
      await back(tester);
      await tab(tester, '채팅');
      await look(tester, 'm15_host_chat');
      await tapText(tester, '김민준');
      await settle(tester);
      await look(tester, 'm16_host_room');
      await typeInto(tester, '네, 30명 가능합니다. 바비큐 숯도 준비해 둘게요.');
      await tapIcon(tester, Icons.send_rounded);
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'm17_host_replied');
      expect(findTextLoose('바비큐 숯도 준비해 둘게요'), findsWidgets, reason: '사장님 답장이 방에 보인다');
    } finally {
      writeQaReport();
    }
  });
}
