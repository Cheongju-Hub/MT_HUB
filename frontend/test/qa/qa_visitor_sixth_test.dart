// 전시 관람객 투어 6(11/15) — 아직 안 본 곳: 탐색 필터·인기 검색어·정렬, 손님이 보는 다른 사람 요청, 알림 눌러 이동,
// AI 픽 결과에서 서비스 자세히 보기·식당 문장·엉뚱한 문장, 객실 카드(옵션 상세), 채팅방 빠른 질문·제안서 카드,
// 예약 내역 회비 안내, 사장님 홈 카드·받은 예약 거절·요청 보드 전체 보기
// flutter test test/qa/qa_visitor_sixth_test.dart --dart-define=MOCK_MODE=true   (결과: build/qa/visitor_sixth/)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'qa_firstuse_kit.dart';
import 'qa_harness.dart';

Future<void> _home(WidgetTester tester) async {
  for (var i = 0; i < 4 && find.text('홈').evaluate().isEmpty; i++) {
    await scrollToTop(tester); // 상세 화면의 뒤로 버튼은 맨 위 사진에 있다
    await back(tester);
  }
  await tab(tester, '홈');
  await scrollToTop(tester);
}

Future<void> _aiPick(WidgetTester tester, String sentence, String name) async {
  await tab(tester, 'AI픽');
  await settle(tester);
  await typeInto(tester, sentence);
  await tapText(tester, 'AI 매칭 시작하기');
  await settle(tester, const Duration(seconds: 4));
  await look(tester, name);
}

void main() {
  setUpAll(loadQaFonts);

  testWidgets('관람객: 탐색 필터, 다른 요청, 알림 이동, AI 픽 여러 문장, 옵션 상세, 채팅, 사장님 홈·거절', (tester) async {
    setUpQaView(tester, folder: 'visitor_sixth');
    try {
      await startLoggedIn(tester);

      // ① 홈 아래쪽, 진행 중 전체보기
      await scrollShot(tester, 's01_home_bottom', by: 1200);
      dumpTexts(tester, 's01_home_bottom');
      await scrollToTop(tester);
      // Q312 — "진행 중 전체보기"는 내 요청 목록으로, "다른 사람들의 요청 전체보기"는 다른 요청으로 (전에는 둘 다 서비스 목록)
      if (await tapText(tester, '전체보기', contains: false)) {
        await look(tester, 's02_ongoing_all');
        expect(findTextLoose('진행 중인 요청'), findsOneWidget);
        await _home(tester);
      }
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -1200), warnIfMissed: false); // 아래쪽 "다른 사람들의 요청"까지
      await settle(tester);
      if (await tapText(tester, '전체보기', contains: false, last: true)) {
        await look(tester, 's03_others_all');
        expect(findTextLoose('지금 올라온 요청'), findsOneWidget);
        await _home(tester);
      }

      // ② 탐색 — 인기 검색어, 카테고리·지역·인원 필터, 정렬
      await tab(tester, '탐색');
      await tapText(tester, '서비스 예약', contains: false);
      await tapText(tester, '#바비큐', contains: false);
      await look(tester, 's10_keyword_chip');
      await tapIcon(tester, Icons.cancel_rounded); // 검색어 지우기
      await look(tester, 's10b_keyword_cleared');
      await scrollToTop(tester);
      await tapText(tester, '식당', contains: false);
      await look(tester, 's11_category_food');
      await tapText(tester, '40명 이상', contains: false);
      await look(tester, 's12_food_40');
      await tapText(tester, '충남·대전', contains: false);
      await look(tester, 's13_food_40_region');
      await tapText(tester, '지역 무관', contains: false);
      await tapText(tester, '인원 무관', contains: false);
      await tapText(tester, '전체', contains: false);
      await settle(tester);
      if (await tapText(tester, '추천순', contains: false)) {
        await look(tester, 's14_sort_sheet');
        if (!await tapText(tester, '낮은 가격순')) await back(tester);
        await look(tester, 's15_sorted');
      }

      // ③ 요청 보드 — 손님이 다른 사람 요청을 볼 때
      await scrollToTop(tester);
      await tapText(tester, '요청 보드', contains: false);
      await look(tester, 's20_board_mine');
      await tapText(tester, '다른 요청', contains: false);
      await look(tester, 's21_board_others');
      // Q312 — 손님 모드의 "다른 요청"은 참고용: 사장님 문구·맞는 요청 배너·견적 버튼이 없다
      expect(findTextLoose('손님 요청을 보고 견적을 보내요'), findsNothing);
      expect(findTextLoose('내 서비스에 맞는 요청'), findsNothing);
      if (await tapText(tester, '워크숍 전세버스 제안 받아요')) {
        await look(tester, 's22_other_post');
        expect(find.text('이 요청에 견적 보내기'), findsNothing);
        expect(find.text('사장님 모드로'), findsOneWidget);
        await scrollShot(tester, 's22b_other_post_bottom', by: 900);
        dumpTexts(tester, 's22b_other_post_bottom');
        await back(tester);
      }
      await tapText(tester, '서비스 예약', contains: false);
      await settle(tester);

      // ④ 알림 눌러 이동
      await _home(tester);
      await tapIcon(tester, Icons.notifications_none_rounded);
      await settle(tester);
      if (await tapText(tester, '새로운 제안이 도착했어요')) {
        await settle(tester, const Duration(seconds: 2));
        await look(tester, 's30_from_notification');
      }
      await _home(tester);
      // Q314 — 알림 목록이 열린 채로 홈 탭을 다시 누르면 홈 첫 화면으로 (전에는 아무 일도 없었다)
      if (find.text('전체 읽음').evaluate().isEmpty) await tapIcon(tester, Icons.notifications_none_rounded); // 알림에서 넘어갔다 돌아오면 목록이 열려 있다
      await settle(tester);
      expect(find.text('전체 읽음'), findsOneWidget);
      await tab(tester, '홈');
      await look(tester, 's31_home_tab_again');
      expect(find.text('전체 읽음'), findsNothing);
      // 탐색 탭 안의 요청 상세도 같다
      await tab(tester, '탐색');
      await tapText(tester, '요청 보드', contains: false);
      await tapText(tester, '다른 요청', contains: false);
      if (await tapText(tester, '워크숍 전세버스 제안 받아요')) {
        expect(find.text('사장님 모드로'), findsOneWidget);
        await tab(tester, '탐색');
        expect(find.text('사장님 모드로'), findsNothing);
        expect(findTextLoose('지금 올라온 요청'), findsOneWidget);
      }
      await tapText(tester, '서비스 예약', contains: false);
      await _home(tester);

      // ⑤ AI 픽 — 결과에서 자세히 보기, 식당 문장, 엉뚱한 문장
      await _aiPick(tester, '12월 1일 청주 근처 30명 MT 펜션, 예산 120만원 바비큐', 's40_aipick_result');
      if (await tapText(tester, '사진·가격 자세히 보기')) {
        await settle(tester, const Duration(seconds: 2));
        await look(tester, 's41_aipick_detail');
        await back(tester);
        await look(tester, 's42_aipick_back');
      }
      await tapText(tester, '나중에 보낼게요');
      await settle(tester);
      await look(tester, 's43_aipick_later');
      await _home(tester);
      await _aiPick(tester, '다음 주 금요일 저녁 청주에서 25명 회식할 고깃집 찾아요. 1인 3만원', 's44_aipick_food');
      await tapText(tester, '나중에 보낼게요');
      await _home(tester);
      await _aiPick(tester, '아무거나 추천해줘', 's45_aipick_vague');
      await tapText(tester, '나중에 보낼게요');
      await _home(tester);
      await _aiPick(tester, '제주도 200명 수학여행 호텔', 's46_aipick_nomatch');
      await tapText(tester, '나중에 보낼게요');
      await _home(tester);

      // ⑥ 서비스 상세 — 객실 카드(옵션 상세), 리뷰
      await tab(tester, '탐색');
      await tapText(tester, '대청호 호수뷰 단체펜션');
      await settle(tester);
      await look(tester, 's50_detail');
      await scrollShot(tester, 's50b_detail_mid', by: 600);
      dumpTexts(tester, 's50b_detail_mid');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -4000), warnIfMissed: false);
      await look(tester, 's50c_detail_bottom');
      await scrollToTop(tester);
      if (await tapText(tester, '기준 ')) {
        await settle(tester);
        await look(tester, 's51_option_detail');
        await back(tester);
      }
      // Q313 — 비슷한 서비스로 들어간 상세에서 뒤로 버튼이 먹어야 한다 (전에는 오류가 나며 그 화면에 갇혔다)
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -4000), warnIfMissed: false);
      await settle(tester);
      if (await tapText(tester, '제천 의림지 황토펜션')) {
        await settle(tester, const Duration(seconds: 2));
        await scrollToTop(tester);
        await look(tester, 's52_similar_detail');
        expect(findTextLoose('의림지황토'), findsWidgets);
        await tapIcon(tester, Icons.chevron_left);
        await settle(tester, const Duration(seconds: 2));
        await look(tester, 's53_similar_back');
        expect(find.text('홈'), findsWidgets, reason: '비슷한 서비스 상세에서 뒤로 가면 목록으로 돌아온다');
        expect(qaErrors.where((e) => e.contains('Null check')), isEmpty);
      }
      await _home(tester);

      // ⑦ 채팅방 — 빠른 질문 보내기, 제안서 카드
      await tab(tester, '채팅');
      final rooms = find.byType(ListTile);
      if (rooms.evaluate().isNotEmpty) {
        await tester.tap(rooms.first, warnIfMissed: false);
      } else {
        await tapText(tester, '의림지');
      }
      await settle(tester);
      if (await tapText(tester, '주차는 몇 대까지 가능한가요?')) {
        await look(tester, 's60_quick_question');
        await settle(tester, const Duration(seconds: 3));
        await look(tester, 's61_question_later');
      }
      // Q314 — 채팅방에서 채팅 탭을 다시 누르면 목록으로
      await tab(tester, '채팅');
      await look(tester, 's62_chat_tab_again');
      expect(findTextLoose('대청호스테이'), findsWidgets, reason: '채팅 목록으로 돌아온다');
      await _home(tester);

      // ⑧ 바로 예약 → 예약 내역 → 회비 안내
      await tab(tester, '탐색');
      await tapText(tester, '속리산 숲속 풀빌라');
      await settle(tester);
      if (await tapText(tester, '예약하기', contains: false)) {
        await tapText(tester, '날짜를 선택해주세요');
        await pickOvernightRange(tester);
        await tapText(tester, '저장');
        await tapText(tester, '예약하고 결제하기');
        await settle(tester, const Duration(seconds: 2));
        await tapText(tester, '카카오페이');
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -900), warnIfMissed: false);
        await tapText(tester, '주문 내용을 확인했으며');
        await tapText(tester, '결제', last: true);
        await settle(tester, const Duration(seconds: 3));
        await tapText(tester, '확인', contains: false, last: true);
        await settle(tester, const Duration(seconds: 2));
      }
      await _home(tester);
      await tab(tester, '마이');
      await tapText(tester, '예약 내역');
      await settle(tester);
      if (await tapText(tester, '회비 안내')) {
        await look(tester, 's70_dues');
      }
      await _home(tester);

      // ⑨ 사장님 — 홈 카드 눌러 이동, 받은 예약 거절, 요청 보드 전체 보기·이미 견적 보낸 요청
      // 손님 모드에서 본 다른 손님 요청 → "사장님 모드로" → 같은 화면에서 견적 버튼이 나온다 (Q312)
      await tab(tester, '탐색');
      await scrollToTop(tester);
      await tapText(tester, '요청 보드', contains: false);
      await tapText(tester, '다른 요청', contains: false);
      if (await tapText(tester, '워크숍 전세버스 제안 받아요')) {
        await tapText(tester, '사장님 모드로', contains: false);
        await settle(tester, const Duration(seconds: 2));
        await look(tester, 's79_after_switch_on_post');
        expect(find.text('이 요청에 견적 보내기'), findsOneWidget);
        // 내 서비스와 같은 종류(전세버스) 요청에는 안내가 없다
        await tapText(tester, '이 요청에 견적 보내기', contains: false);
        expect(find.text('견적 제출하기'), findsOneWidget);
        expect(findTextLoose('종류가 달라요'), findsNothing);
        await back(tester);
      }
      await tab(tester, '홈');
      await scrollToTop(tester);
      await switchMode(tester, toHost: true);
      await look(tester, 's80_host_home');
      if (await tapText(tester, '맞는 새 요청', contains: false)) {
        await look(tester, 's81_host_new_requests');
        await _home(tester);
      }
      if (await tapText(tester, '확정 대기 예약', contains: false)) {
        await look(tester, 's82_host_pending');
        if (await tapText(tester, '거절', contains: false)) {
          await look(tester, 's83_reject_confirm');
          for (final label in ['거절하기', '거절할게요', '거절']) {
            if (find.text(label).evaluate().isNotEmpty) {
              await tapText(tester, label, contains: false, last: true);
              break;
            }
          }
          await settle(tester, const Duration(seconds: 2));
          await look(tester, 's84_after_reject');
        }
        await _home(tester);
      }
      await tab(tester, '요청 보드');
      await tapText(tester, '전체 보기', contains: false);
      await look(tester, 's85_board_all');
      await scrollShot(tester, 's85b_board_all_more', by: 900);
      dumpTexts(tester, 's85b_board_all_more');
      await scrollToTop(tester);
      await tapText(tester, '식당', contains: false);
      await look(tester, 's86_board_food');
      if (await tapText(tester, '견적 1개')) {
        await look(tester, 's87_host_other_category_post');
        await scrollShot(tester, 's87b_post_bottom', by: 900);
        dumpTexts(tester, 's87b_post_bottom');
        if (await tapText(tester, '이 요청에 견적 보내기', contains: false, last: true)) {
          await look(tester, 's88_quote_other_category');
          // Q315 — 내 서비스(펜션·전세버스)와 종류가 다른 요청(식당)에 견적을 쓸 때는 한 줄로 알린다
          expect(findTextLoose('종류가 달라요'), findsOneWidget);
        }
      }
    } finally {
      writeQaReport();
    }
  });
}
