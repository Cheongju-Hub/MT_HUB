// 기능 흐름 확인 — 옵션 상세·예약 시트·호스트 옵션 폼 (Mock 모드 전용)
// flutter test test/qa/qa_feature_test.dart --dart-define=MOCK_MODE=true --timeout 90s
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('옵션 상세 → 이 옵션으로 예약', (tester) async {
    setUpQaView(tester, folder: 'feature_option');
    await startLoggedIn(tester);
    await tab(tester, '탐색');
    await tapText(tester, '가평 숲속 독채 펜션');
    await shot(tester, '01_service_detail');
    await scrollShot(tester, '02_service_options', by: 380);
    await tapText(tester, '별채 (소규모)');
    await shot(tester, '03_option_detail');
    await tapText(tester, '독채 전체 (복층)'); // 다른 옵션으로 전환
    await shot(tester, '04_option_switched');
    await tapText(tester, '이 옵션으로 예약하기');
    await shot(tester, '05_booking_sheet_preselected');
    writeQaReport();
  });

  testWidgets('호스트: 옵션 수정 폼', (tester) async {
    setUpQaView(tester, folder: 'feature_host');
    await startLoggedIn(tester);
    await tab(tester, '마이');
    await tapText(tester, '내 서비스 관리');
    await shot(tester, '01_host_services');
    await tapText(tester, '독채 전체 (복층)');
    await shot(tester, '02_option_edit_form');
    await scrollShot(tester, '03_option_edit_form_bottom', by: 500);
    writeQaReport();
  });

  testWidgets('리뷰 정렬', (tester) async {
    setUpQaView(tester, folder: 'feature_reviews');
    await startLoggedIn(tester);
    await tab(tester, '탐색');
    await tapText(tester, '가평 숲속 독채 펜션');
    await scrollShot(tester, '01_reviews', by: 1250);
    await tapText(tester, '별점 낮은순');
    await shot(tester, '02_reviews_low_first');
    writeQaReport();
  });
}
