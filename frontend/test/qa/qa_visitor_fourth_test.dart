// 전시 관람객 투어 4(11/15) — 아직 안 본 곳: 내 요청 수정·마감, 리뷰 쓰기, 프로필 수정, 사장님 서비스 수정,
// 로그아웃 뒤 다음 관람객이 같은 폰으로 다시 들어올 때 앞 사람 흔적
// flutter test test/qa/qa_visitor_fourth_test.dart --dart-define=MOCK_MODE=true   (결과: build/qa/visitor_fourth/)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'qa_firstuse_kit.dart';
import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('관람객: 요청 수정·마감, 리뷰, 프로필, 서비스 수정, 로그아웃 뒤 다음 관람객', (tester) async {
    setUpQaView(tester, folder: 'visitor_fourth');
    try {
      await startLoggedIn(tester);

      // ① 내 요청 → 수정 → 마감
      await tab(tester, '마이');
      await look(tester, 'f01_my');
      if (await tapText(tester, '내 요청')) {
        await settle(tester);
        await look(tester, 'f02_my_requests');
        await tapText(tester, '제안 2개 확인');
        await settle(tester);
        await look(tester, 'f04_request_detail');
        if (await tapText(tester, '요청 수정', contains: false)) {
          await settle(tester);
          await look(tester, 'f05_request_edit');
          await scrollShot(tester, 'f05b_request_edit_scrolled', by: 700);
          await back(tester);
        }
        if (await tapText(tester, '요청 마감하기', contains: false)) {
          await settle(tester);
          await look(tester, 'f06_close_confirm');
          await tapText(tester, '닫기', contains: false, last: true);
          await settle(tester);
        }
        await back(tester);
        await back(tester);
      }
      await tab(tester, '홈');
      await scrollToTop(tester);
      await look(tester, 'f03_home');

      // ② 리뷰 작성 대기 → 리뷰 쓰기
      await tab(tester, '마이');
      if (await tapText(tester, '리뷰 작성 대기')) {
        await settle(tester);
        await look(tester, 'f10_review_pending');
        if (await tapText(tester, '리뷰 쓰기')) {
          await settle(tester);
          await look(tester, 'f11_review_sheet');
          await back(tester);
        }
        await back(tester);
      }

      // ③ 프로필 수정
      if (await tapText(tester, '프로필 수정')) {
        await settle(tester);
        await look(tester, 'f20_profile_edit');
        await back(tester);
      }

      // ④ 사장님 모드 → 내 서비스 관리 → 서비스 수정
      await tab(tester, '홈');
      await scrollToTop(tester);
      await switchMode(tester, toHost: true);
      await tab(tester, '마이');
      await tapText(tester, '내 서비스 관리');
      await settle(tester);
      await look(tester, 'f30_host_services');
      if (await tapIcon(tester, Icons.edit_outlined) || await tapText(tester, '수정')) {
        await settle(tester);
        await look(tester, 'f31_service_edit');
        await scrollShot(tester, 'f31b_service_edit_scrolled', by: 700);
        await back(tester);
      }
      await back(tester);

      // ⑤ 로그아웃 → 다음 관람객이 다시 들어온다
      await tab(tester, '마이');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000), warnIfMissed: false);
      await settle(tester);
      await look(tester, 'f40_my_bottom');
      await tapText(tester, '로그아웃', last: true);
      await settle(tester);
      await look(tester, 'f41_logout_confirm');
      await tapText(tester, '로그아웃', last: true);
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'f42_login_again');
      await tapText(tester, '데모로 둘러보기');
      await settle(tester, const Duration(seconds: 3));
      await look(tester, 'f43_next_visitor_home');
      // Q310 — 같은 데모 계정을 다음 관람객이 쓰면 앞 사람이 고른 사장님 모드가 남지 않고 기본(손님)으로 연다
      expect(find.text('탐색'), findsOneWidget, reason: '다음 관람객은 손님 탭바로 시작해야 한다');
      expect(find.text('요청 보드'), findsNothing);
      await tab(tester, '마이');
      await look(tester, 'f44_next_visitor_my');
    } finally {
      writeQaReport();
    }
  });
}
