// 기능 흐름 확인 — 옵션 상세·예약 시트·호스트 옵션 폼 (Mock 모드 전용)
// flutter test test/qa/qa_feature_test.dart --dart-define=MOCK_MODE=true --timeout 90s
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:space_hub/models/payment.dart';
import 'package:space_hub/services/api_service.dart';

import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('옵션 상세 → 이 옵션으로 예약', (tester) async {
    setUpQaView(tester, folder: 'feature_option');
    await startLoggedIn(tester);
    await tab(tester, '탐색'); // 데모 계정 본인의 서비스(청주 숲속 독채)는 사장님 보기로 열리므로 다른 사장님 서비스로
    await tapText(tester, '대청호 호수뷰 단체펜션');
    await shot(tester, '01_service_detail');
    await scrollShot(tester, '02_service_options', by: 380);
    await tapText(tester, '별관 단독');
    await shot(tester, '03_option_detail');
    await tapText(tester, '본관 전체'); // 다른 옵션으로 전환
    await shot(tester, '04_option_switched');
    await tapText(tester, '이 옵션으로 예약하기');
    await shot(tester, '05_booking_sheet_preselected');
    writeQaReport();
  });

  testWidgets('사장님: 옵션 수정 폼', (tester) async {
    setUpQaView(tester, folder: 'feature_host');
    await startLoggedIn(tester);
    await tab(tester, '마이');
    await tapText(tester, '내 서비스 관리');
    await shot(tester, '01_host_services');
    await tapText(tester, '독채 전체 (복층)');
    await shot(tester, '02_option_edit_form');
    await expectAboveKeyboard(tester, '수정하기', '02b_option_edit_keyboard', focus: find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField)).last);
    await scrollShot(tester, '03_option_edit_form_bottom', by: 500);
    writeQaReport();
  });

  testWidgets('사장님: 예약 기록이 있는 옵션은 지우지 않고 이유를 알려 준다', (tester) async {
    // 서버는 예약 기록이 있는 옵션을 지우지 못해 이유 없는 오류가 났다 (통합테스트 I-24)
    setUpQaView(tester, folder: 'feature_host_option_delete');
    await startLoggedIn(tester);
    await tab(tester, '마이');
    await tapText(tester, '내 서비스 관리');
    // "독채 전체 (복층)" 옵션 줄의 X — 받은 예약 2건 (화면 밖 다른 탭에도 X 아이콘이 있어 줄 안에서 찾는다)
    // 웹 넓은 화면은 소개 패널과 앱을 감싼 바깥 Row가 더 있어 맨 바깥 줄엔 X가 여러 개다 — X가 하나뿐인 가장 가까운 줄
    final rows = find.ancestor(of: find.text('독채 전체 (복층)'), matching: find.byType(Row));
    Finder? closeX;
    for (var i = 0; i < rows.evaluate().length; i++) {
      final x = find.descendant(of: rows.at(i), matching: find.byIcon(Icons.close_rounded));
      if (x.evaluate().length == 1) {
        closeX = x;
        break;
      }
    }
    expect(closeX, isNotNull, reason: '옵션 줄의 X를 찾지 못했어요');
    await tester.tap(closeX!);
    await settle(tester);
    await shot(tester, '01_option_delete_blocked');
    expect(find.text('삭제할 수 없는 옵션이에요'), findsOneWidget);
    expect(find.text('삭제하기'), findsNothing); // 지우는 버튼 자체가 없다
    await tapText(tester, '확인', contains: false);
    expect(find.text('독채 전체 (복층)'), findsWidgets); // 옵션은 그대로
    writeQaReport();
  });

  testWidgets('예약 결제 → 환불 미리보기 → 취소', (tester) async {
    setUpQaView(tester, folder: 'feature_cancel');
    await startLoggedIn(tester);
    // 5일 뒤 예약을 결제까지 끝낸 상태로 만든다 (환불 70% 구간)
    final start = DateTime.now().add(const Duration(days: 5));
    await tester.runAsync(() async {
      final id = await ApiService.createReservation(optionId: 'opt-1', startDate: start, endDate: start.add(const Duration(days: 1)), headcount: 10);
      final prepare = await ApiService.preparePayment(reservationId: id, method: PayMethod.card, amount: 250000);
      await ApiService.confirmPayment(reservationId: id, prepare: prepare, method: PayMethod.card);
    });
    await tab(tester, '마이');
    await tapText(tester, '예약 내역');
    await settle(tester, const Duration(seconds: 1));
    await shot(tester, '01_reservation_paid');
    await tapText(tester, '예약 취소');
    await shot(tester, '02_refund_preview');
    await expectAboveKeyboard(tester, '취소하기', '02b_refund_keyboard', focus: find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField))); // 사유를 쓰는 중에도 칸과 취소하기가 보인다
    await tapText(tester, '취소하기');
    await settle(tester, const Duration(seconds: 1));
    await shot(tester, '03_reservation_refunded');
    expect(find.text('일부 환불'), findsOneWidget);
    expect(find.text('환불 ₩175,000'), findsOneWidget);
    writeQaReport();
  });

  testWidgets('사장님 받은 리뷰 · 카테고리 시세', (tester) async {
    setUpQaView(tester, folder: 'feature_misc');
    await startLoggedIn(tester);
    await tapText(tester, '식당', contains: false); // 웹에선 소개 패널 "펜션·식당·…" 글을 먼저 잡았다
    await shot(tester, '01_category');
    await back(tester);
    await tab(tester, '마이');
    await tapText(tester, '받은 리뷰');
    await shot(tester, '02_host_reviews');
    expect(find.text('리뷰 3개'), findsOneWidget);
    writeQaReport();
  });

  testWidgets('리뷰 정렬', (tester) async {
    setUpQaView(tester, folder: 'feature_reviews');
    await startLoggedIn(tester);
    await tab(tester, '탐색');
    await tapText(tester, '대청호 호수뷰 단체펜션');
    await scrollShot(tester, '01_reviews', by: 1250);
    await tapText(tester, '별점 낮은순');
    await shot(tester, '02_reviews_low_first');
    writeQaReport();
  });
}
