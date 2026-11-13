// 데모(Mock)에서 손님이 제안을 거절한다 — 에뮬레이터에서 "제안 거절에 실패했어요"가 떴던 것(11/8)의 재발 방지
// 데모 글의 제안 목록은 고정 리스트라 직접 지우면 오류가 난다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('데모: 제안 거절 → 카드가 사라지고 제안 수가 줄어든다', (tester) async {
    setUpQaView(tester, folder: 'reject_mock');
    await startLoggedIn(tester);
    // 작은 화면에서는 홈 진행 카드의 버튼이 아래에 있어 먼저 내린다
    await tester.scrollUntilVisible(find.text('제안 2개 비교하고 고르기'), 300, scrollable: find.byType(Scrollable).first);
    expect(await tapText(tester, '제안 2개 비교하고 고르기'), isTrue);
    await settle(tester);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -900), warnIfMissed: false);
    await settle(tester);
    await shot(tester, '01_bids');
    // 작은 폰·큰 글씨에서는 두 번째 카드 버튼이 하단 수락 막대 밑에 있어 먼저 화면 안으로 올린다
    await tester.ensureVisible(find.widgetWithText(TextButton, '거절').last);
    await settle(tester);
    await tester.tap(find.widgetWithText(TextButton, '거절').last);
    await settle(tester);
    await tapText(tester, '거절하기');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('제안 거절에 실패했어요'), findsNothing);
    expect(find.text('제안을 거절했어요'), findsOneWidget);
    await settle(tester);
    await shot(tester, '02_rejected');
    expect(find.text('사장님 대청호스테이'), findsNothing); // 거절한 두 번째 제안
    expect(find.text('사장님 의림지황토'), findsOneWidget);
    expect(qaErrors, isEmpty);
    writeQaReport();
  });
}
