// 탐색 지역 버튼 (Q303) — 지역을 글자로 치지 않고 버튼으로 거른다
// flutter test test/qa/qa_region_filter_test.dart --dart-define=MOCK_MODE=true
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/core/korean_text.dart';

import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('탐색: 지역 버튼으로 거르기', (tester) async {
    setUpQaView(tester, folder: 'region_filter');
    await startLoggedIn(tester);
    await tab(tester, '탐색');
    await settle(tester);
    await shot(tester, '01_region_row');
    expect(find.text('지역 무관'), findsOneWidget);
    expect(find.text('청주·충북'), findsOneWidget);
    // Mock에 경기·강원 서비스는 없다 → 눌러도 0건인 버튼은 보이지 않는다
    expect(find.text('강원'), findsNothing);

    expect(await tapText(tester, '충남·대전'), isTrue);
    await settle(tester);
    await shot(tester, '02_daejeon');
    expect(find.text(keepWords('대청호 호수뷰 단체펜션')), findsNothing);
    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text(keepWords('세종 45인승 관광버스')), 300, scrollable: list);
    expect(find.text(keepWords('세종 45인승 관광버스')), findsOneWidget);

    await tester.drag(list, const Offset(0, 3000));
    await settle(tester);
    expect(await tapText(tester, '지역 무관'), isTrue);
    await settle(tester);
    await tester.scrollUntilVisible(find.text(keepWords('대청호 호수뷰 단체펜션')), 300, scrollable: list);
    expect(find.text(keepWords('대청호 호수뷰 단체펜션')), findsOneWidget);
    writeQaReport();
  });
}
