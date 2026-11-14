// 전시 관람객 투어 이어서(11/14) — 새로 가입한 사람이 서비스를 등록하면 사장님 모드로 넘어가고, 손님 모드로 돌아갈 수 있는가
// flutter test test/qa/qa_newhost_mode_test.dart --dart-define=MOCK_MODE=true   (결과: build/qa/newhost_mode/)
import 'package:flutter_test/flutter_test.dart';

import 'qa_firstuse_kit.dart';
import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('새 사장님: 가입 → 서비스 등록 → 모드 전환', (tester) async {
    setUpQaView(tester, folder: 'newhost_mode');
    try {
      await signUpNew(tester, email: 'newhost1114@gmail.com');
      await look(tester, 'n01_home_new');
      await tab(tester, '마이');
      await tapText(tester, '서비스 등록하고 사장님 시작하기');
      if (!await tapText(tester, '서비스 등록하기')) await tapText(tester, '새 서비스');
      await typeInto(tester, '청주 숲속 단체펜션');
      await typeInto(tester, '충북 청주', index: 1);
      await typeInto(tester, '30명까지 묵을 수 있는 독채 펜션이에요. 바비큐장 있어요.', index: 2);
      await tapText(tester, '등록하기', contains: false, last: true);
      await settle(tester, const Duration(seconds: 2));
      await look(tester, 'n02_registered');
      await back(tester);
      await back(tester);
      await look(tester, 'n03_after_back');
      // Q307 — 서비스를 처음 등록하면 탭바까지 사장님 모드 (전에는 마이만 사장님 화면, 탭바는 손님 탭)
      expect(find.text('요청 보드'), findsOneWidget);
      expect(find.text('AI픽'), findsNothing);
      await tab(tester, '홈');
      await scrollToTop(tester);
      await look(tester, 'n04_home_after_register');
      await switchMode(tester, toHost: true);
      await look(tester, 'n05_host_mode');
      await switchMode(tester, toHost: false);
      await look(tester, 'n06_guest_mode');
      expect(find.text('AI픽'), findsOneWidget, reason: '손님 모드로 돌아가면 손님 탭');
    } finally {
      writeQaReport();
    }
  });
}
