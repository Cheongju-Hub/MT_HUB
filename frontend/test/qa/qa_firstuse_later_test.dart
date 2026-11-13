// 처음 보는 테스터의 사용성 투어(11/14) — 제안을 수락한 뒤 "나중에"를 누른 손님이 탐색·홈에서 결제로 다시 들어간다
// flutter test test/qa/qa_firstuse_later_test.dart --dart-define=MOCK_MODE=true   (결과: build/qa/firstuse_*/)
import 'package:flutter_test/flutter_test.dart';

import 'qa_firstuse_kit.dart';
import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('처음 손님: 수락 뒤 "나중에" → 홈에서 결제로 다시 들어간다', (tester) async {
    setUpQaView(tester, folder: 'firstuse_later');
    try {
      await signUpNew(tester, email: 'later1114@gmail.com');
      await tapText(tester, '첫 조건 올리고');
      await tapText(tester, '펜션', last: true);
      await settle(tester);
      await tapText(tester, '날짜를 선택해주세요');
      await tapText(tester, '확인', contains: false);
      await tapText(tester, '사장님들께 제안 요청하기');
      await settle(tester, const Duration(seconds: 10));
      if (find.text('좋아요').evaluate().isNotEmpty) await tapText(tester, '좋아요', contains: false);
      await settle(tester, const Duration(seconds: 6));
      await tapText(tester, '비교하고 고르기');
      await tapText(tester, '수락하기');
      await tapText(tester, '제안 수락');
      await settle(tester, const Duration(seconds: 2));
      await tapText(tester, '나중에', contains: false);
      await look(tester, 'l01_after_later');
      // Q290 — 수락한 내 요청 카드에 다음 행동(예약·결제)이 보이고, 눌러서 예약 내역으로 갈 수 있다
      expect(await tapText(tester, '예약·결제 확인하기'), isTrue);
      await look(tester, 'l01b_detail_accepted');
      expect(await tapText(tester, '예약 내역 보기'), isTrue);
      await look(tester, 'l01c_reservations_unpaid');
      await tab(tester, '홈');
      await scrollToTop(tester);
      await look(tester, 'l02_home_unpaid');
      expect(await tapText(tester, '결제하기'), isTrue);
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'l03_after_home_pay');
    } finally {
      writeQaReport();
    }
  });
}
