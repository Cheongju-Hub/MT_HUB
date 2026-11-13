// 전시(11/24) 첫 2분 — 관람객이 손님 폰에서 요청을 올리고, 맞는 사장님께 직접 보내고, 기다리는 화면에서 제안이 도착하는 장면 (Q295~)
// flutter test test/qa/qa_exhibition_test.dart --dart-define=MOCK_MODE=true   (결과: build/qa/exhibition/)
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/screens/main_navigation.dart' show debugMockBidDelays;

import 'qa_firstuse_kit.dart';
import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('전시 손님: 요청 → 맞는 사장님께 보내기 → 기다리는 화면에 제안 도착', (tester) async {
    setUpQaView(tester, folder: 'exhibition');
    // 실서버처럼 첫 제안이 늦게 오게 — 기다리는 화면을 본 뒤 그 화면에서 제안을 맞는다
    debugMockBidDelays = const [25, 28, 31];
    try {
      await signUpNew(tester, email: 'expo1124@gmail.com');
      await tapText(tester, '첫 조건 올리고');
      await tapText(tester, '펜션', last: true);
      await settle(tester);
      await tapText(tester, '날짜를 선택해주세요');
      await tapText(tester, '확인', contains: false);
      await tapText(tester, '사장님들께 제안 요청하기');
      await look(tester, 'e01_request_sent');
      // 올린 그 자리에서 맞는 사장님께 직접 보낸다 (실서버는 키워드 등록 사장님에게만 알림이 간다)
      expect(findTextLoose('맞는 사장님께 바로 보내기'), findsOneWidget);
      expect(find.text('좋아요'), findsOneWidget, reason: '보내지 않고 닫는 길도 있어야 한다');
      await tapText(tester, '맞는 사장님께 바로 보내기');
      await look(tester, 'e02_nudge_sheet');
      expect(findTextLoose('3곳에 내 요청 보내기'), findsOneWidget);
      await tapText(tester, '3곳에 내 요청 보내기');
      await settle(tester);
      await look(tester, 'e03_nudge_sent');
      expect(findTextLoose('내 요청을 보냈어요'), findsOneWidget);

      // 내 요청 상세 — 진행 상황(직접 보냄)이 보이고, 머무는 동안 제안이 도착하면 이 화면이 바로 바뀐다
      final mine = kPosts.first;
      await tapText(tester, mine.title);
      await look(tester, 'e04_detail_waiting');
      expect(kPosts.first.bids, isEmpty);
      expect(findTextLoose('사장님 3곳에 직접 보냈어요'), findsOneWidget);
      expect(findTextLoose('첫 제안 기다리는 중'), findsOneWidget);
      expect(findTextLoose('3곳에 보냈어요 · 제안을 기다리는 중'), findsOneWidget, reason: '아래 고정 막대도 보낸 상태');
      await scrollShot(tester, 'e05_detail_waiting_more', by: 500);
      // 남은 곳에 더 보내기 — 이미 보낸 곳은 "보냄 ✓"
      if (await tapText(tester, '다른 사장님께도 보내기')) {
        await look(tester, 'e06_nudge_again');
        expect(findTextLoose('보냄 ✓'), findsNWidgets(3));
        await back(tester);
      }
      await settle(tester, const Duration(seconds: 20));
      await look(tester, 'e07_detail_after_bids');
      expect(kPosts.first.bids, isNotEmpty, reason: 'Mock 제안이 도착해야 한다');
      expect(findTextLoose('첫 제안 기다리는 중'), findsNothing, reason: '제안이 오면 기다리는 패널 대신 제안이 보여야 한다');
      for (final b in kPosts.first.bids) {
        expect(findTextLoose('사장님 ${b.hostName}'), findsWidgets, reason: '${b.hostName} 제안이 이 화면에 그려져야 한다');
      }
    } finally {
      debugMockBidDelays = const [4, 9, 16];
      writeQaReport();
    }
  });
}
