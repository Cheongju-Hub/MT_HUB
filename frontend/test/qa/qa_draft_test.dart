// 요청서 임시저장 — 나갈 때 저장하고 다시 들어오면 이어서 쓴다 (Mock 모드 전용)
// flutter test test/qa/qa_draft_test.dart --dart-define=MOCK_MODE=true --timeout 60s
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/services/api_service.dart';

import 'qa_harness.dart';

Future<void> _openPensionForm(WidgetTester tester) async {
  await openRequestForm(tester, '펜션');
}

void main() {
  setUpAll(loadQaFonts);

  testWidgets('고친 내용을 임시저장하고 이어서 쓴다', (tester) async {
    setUpQaView(tester, folder: 'flow_draft');
    await startLoggedIn(tester);
    await _openPensionForm(tester);
    expect(find.text('작성하던 요청이 있어요'), findsNothing);

    // 아무것도 고치지 않으면 묻지 않고 나간다
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('작성 중인 내용이 있어요'), findsNothing);

    await _openPensionForm(tester);
    // 작은 화면에서는 목록을 내려야 항목이 만들어진다
    for (var i = 0; i < 8 && find.text('풀빌라').hitTestable().evaluate().isEmpty; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -200), warnIfMissed: false);
      await settle(tester);
    }
    await tapText(tester, '풀빌라');
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await shot(tester, '01_leave_dialog');
    expect(find.text('작성 중인 내용이 있어요'), findsOneWidget);

    // 바깥을 누르면 계속 작성
    // 넓은 화면(웹)에서는 앱이 가운데 폰 폭으로 모이므로, 화면 구석이 아니라 앱 영역의 구석을 누른다
    await tester.tapAt(tester.getTopLeft(find.byType(Navigator).first) + const Offset(10, 10));
    await settle(tester);
    expect(find.text('작성 중인 내용이 있어요'), findsNothing);
    expect(find.text('풀빌라'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await settle(tester);
    await tapText(tester, '임시저장', contains: false);
    await settle(tester);
    final saved = await ApiService.fetchDraft();
    expect(saved, isNotNull);
    expect(saved!['category'], ApiService.categoryCode('펜션'));
    expect((jsonDecode(saved['content'] as String) as Map)['room'], '풀빌라');

    await _openPensionForm(tester);
    await shot(tester, '02_resume_dialog');
    await tapText(tester, '이어서 작성', contains: false);
    await settle(tester);
    await shot(tester, '03_resumed');
    expect(find.text('작성 중인 내용이 있어요'), findsNothing);

    // 이어 쓴 직후는 고친 것이 없으므로 그냥 나간다
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('작성 중인 내용이 있어요'), findsNothing);

    await _openPensionForm(tester);
    await tapText(tester, '새로 작성');
    await settle(tester);
    expect(await ApiService.fetchDraft(), isNull);
    expect(qaErrors, isEmpty);
    await tester.binding.handlePopRoute();
    await settle(tester, const Duration(seconds: 11));
    writeQaReport();
  });
}
