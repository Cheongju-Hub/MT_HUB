// 처음 보는 테스터의 사용성 투어(11/14) — 새로 가입한 사람이 서비스를 등록해 사장님으로 요청 보드에서 먼저 견적을 보낸다
// flutter test test/qa/qa_firstuse_host_test.dart --dart-define=MOCK_MODE=true   (결과: build/qa/firstuse_*/)
import 'package:flutter_test/flutter_test.dart';

import 'qa_firstuse_kit.dart';
import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('처음 사장님: 가입 → 서비스 등록 → 요청 보드 → 먼저 제안', (tester) async {
    setUpQaView(tester, folder: 'firstuse_host');
    try {
      await signUpNew(tester, email: 'host1114@gmail.com');
      // 사장님은 어디서 시작하나 — 홈에서 사장님 입구를 찾는다
      await scrollShot(tester, 'h01_home_scrolled', by: 1400);
      await scrollShot(tester, 'h02_home_bottom', by: 1400);
      await scrollToTop(tester);
      await tab(tester, '마이');
      await look(tester, 'h03_my');
      await scrollShot(tester, 'h04_my_scrolled', by: 600);
      await tapText(tester, '서비스 등록하고 사장님 시작하기');
      await look(tester, 'h05_host_services_empty');
      if (!await tapText(tester, '서비스 등록하기')) await tapText(tester, '새 서비스');
      await look(tester, 'h06_service_form');
      await tapText(tester, '등록하기', contains: false, last: true);
      await look(tester, 'h07_service_form_empty_submit');
      await typeInto(tester, '청주 숲속 단체펜션');
      await typeInto(tester, '충북 청주', index: 1);
      await typeInto(tester, '30명까지 묵을 수 있는 독채 펜션이에요. 바비큐장 있어요.', index: 2);
      await look(tester, 'h08_service_form_filled');
      await tapText(tester, '등록하기', contains: false, last: true);
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'h09_service_registered');
      // 다음 할 일 — 맞는 손님 요청 보기
      await tapText(tester, '맞는 손님 요청 보기');
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'h10_request_board');
      await scrollShot(tester, 'h11_request_board_scrolled', by: 600);
      await scrollToTop(tester);
      // 첫 요청 카드를 연다
      if (await tapText(tester, '찾아요')) {
        await look(tester, 'h12_request_detail');
        await scrollShot(tester, 'h13_request_detail_scrolled', by: 700);
        await tapText(tester, '이 요청에 견적 보내기');
        await look(tester, 'h14_quote_sheet');
        await tapText(tester, '제출하기', contains: false, last: true);
        await look(tester, 'h15_quote_empty_submit');
        await typeInto(tester, '800000');
        await tapText(tester, '기본 문구 넣기');
        await look(tester, 'h16_quote_filled');
        await tapText(tester, '제출하기', contains: false, last: true);
        await settle(tester, const Duration(seconds: 2));
        await look(tester, 'h17_quote_sent');
        await tapText(tester, '확인', contains: false);
        await look(tester, 'h18_after_quote');
        await back(tester);
      }
      // 사장님 홈
      await tab(tester, '홈');
      await look(tester, 'h19_home_host');
      await tab(tester, '마이');
      await look(tester, 'h20_my_host');
      await scrollShot(tester, 'h21_my_host_scrolled', by: 600);
      await scrollToTop(tester); // 사장님 모드 마이는 사장님 메뉴가 맨 위 (Q304)
      expect(find.text('내 서비스 관리'), findsOneWidget);
      expect(find.text('찜 목록'), findsNothing, reason: '사장님 모드 마이에 손님 보관함이 섞이지 않는다');
      for (final menu in ['보낸 견적', '받은 예약', '받은 리뷰']) {
        if (await tapText(tester, menu)) {
          await look(tester, 'h22_${menu.replaceAll(' ', '_')}');
          await back(tester);
        }
      }
      await tab(tester, '채팅');
      await look(tester, 'h25_chat_host');
    } finally {
      writeQaReport();
    }
  });
}
