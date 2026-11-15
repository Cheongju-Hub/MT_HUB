// 전시 관람객 투어 5(11/15) — 아직 안 본 곳: 탐색 검색(결과·없는 검색어), 서비스 공유·비슷한 서비스, 손님 쪽 채팅방,
// 마이의 알림 설정·비밀번호 변경·자주 묻는 질문·이용약관, 사장님 키워드 알림·옵션 상세
// flutter test test/qa/qa_visitor_fifth_test.dart --dart-define=MOCK_MODE=true   (결과: build/qa/visitor_fifth/)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'qa_firstuse_kit.dart';
import 'qa_harness.dart';

Future<void> _submitSearch(WidgetTester tester, String text) async {
  await typeInto(tester, text);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await settle(tester);
}

void main() {
  setUpAll(loadQaFonts);

  testWidgets('관람객: 검색, 공유·비슷한 서비스, 채팅, 마이 설정, 사장님 키워드·옵션', (tester) async {
    setUpQaView(tester, folder: 'visitor_fifth');
    try {
      await startLoggedIn(tester);

      // ① 탐색 검색
      await tab(tester, '탐색');
      await look(tester, 'v01_explore');
      await _submitSearch(tester, '대청호');
      await look(tester, 'v02_search_hit');
      await _submitSearch(tester, '스키장');
      await look(tester, 'v03_search_miss');
      await _submitSearch(tester, '');
      await settle(tester);

      // ② 서비스 상세 → 공유 → 비슷한 서비스
      await tapText(tester, '속리산 숲속 풀빌라');
      await settle(tester);
      if (await tapIcon(tester, Icons.share_outlined)) {
        await settle(tester);
        await look(tester, 'v10_share');
        // Q311 — 공유 글에 "을(를)" 같은 기계 조사를 쓰지 않는다
        expect(findTextLoose('을(를)'), findsNothing);
        expect(findTextLoose('"속리산 숲속 풀빌라" 검색해 보세요'), findsOneWidget);
        // Q316 — 작은 폰·큰 글씨에서도 공유 창이 넘치지 않는다 ("글 복사하기" 버튼이 잘렸다)
        expect(qaErrors.where((e) => e.contains('overflowed')), isEmpty);
        await back(tester);
      }
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -4000), warnIfMissed: false);
      await settle(tester);
      await look(tester, 'v11_detail_bottom');
      await back(tester);

      // ③ 손님 채팅방
      await tab(tester, '채팅');
      await look(tester, 'v20_chat_list');
      final rooms = find.byType(ListTile);
      if (rooms.evaluate().isNotEmpty) {
        await tester.tap(rooms.first, warnIfMissed: false);
      } else {
        await tapText(tester, '의림지');
      }
      await settle(tester);
      await look(tester, 'v21_chat_room');
      await back(tester);

      // ④ 마이 설정류
      await tab(tester, '마이');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000), warnIfMissed: false);
      await settle(tester);
      for (final (label, name) in [
        ('알림 설정', 'v30_alarm'),
        ('비밀번호 변경', 'v31_password'),
        ('회원정보 수정', 'v32_member_edit'),
        ('자주 묻는 질문', 'v33_faq'),
        ('서비스 이용약관', 'v34_terms'),
      ]) {
        if (await tapText(tester, label, contains: false, last: true)) {
          await settle(tester);
          await look(tester, name);
          if (name == 'v30_alarm') {
            // Q311 — 손님 모드 알림 설정엔 사장님만 받는 알림(키워드 새 요청·내 서비스 리뷰)이 없다
            expect(find.text('키워드 알림'), findsNothing);
            expect(find.text('리뷰 알림'), findsNothing);
          }
          await back(tester);
          await settle(tester);
        }
      }

      // ⑤ 사장님 — 키워드 알림, 옵션 상세
      await tab(tester, '홈');
      await scrollToTop(tester);
      await switchMode(tester, toHost: true);
      await tab(tester, '마이');
      await scrollToTop(tester); // 큰 글씨에선 앞에서 내려 둔 마이 화면 아래에서 시작해 위쪽 메뉴를 못 찾았다
      if (await tapText(tester, '새 요청 알림 키워드')) {
        await settle(tester);
        await look(tester, 'v40_keywords');
        expect(find.text('키워드 알림'), findsOneWidget);
        expect(find.text('리뷰 알림'), findsOneWidget);
        await back(tester);
      }
      await tapText(tester, '내 서비스 관리');
      await settle(tester);
      if (await tapText(tester, '독채 전체 (복층)')) {
        await settle(tester);
        await look(tester, 'v41_option');
        await scrollShot(tester, 'v41b_option_scrolled', by: 700);
        await back(tester);
      }
      if (await tapText(tester, '옵션 추가')) {
        await settle(tester);
        await look(tester, 'v42_option_add');
        await back(tester);
      }
    } finally {
      writeQaReport();
    }
  });
}
