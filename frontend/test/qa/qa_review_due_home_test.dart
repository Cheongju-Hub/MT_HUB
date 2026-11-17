// 이용이 끝난 결제 완료 예약 — 홈 "진행 중"이 리뷰 쓰기로 이끌고, 리뷰를 쓰면 진행 중에서 빠진다 (Mock 모드)
// 전시 APK 점검(11/15): 시연 리뷰 장면 예약(어제 끝남)이 홈에 "예약 확인하기"로만 남아 리뷰 쓰기를 찾기 어려웠다
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/services/api_service.dart';

import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('이용 끝난 예약은 홈에서 리뷰 쓰기, 쓰고 나면 진행 중에서 빠진다', (tester) async {
    setUpQaView(tester, folder: 'review_due_home');
    String day(int after) => DateTime.now().add(Duration(days: after)).toIso8601String().substring(0, 10);
    ApiService.mockPutReservation({
      'reservationId': 'mock-res-used', 'hostName': '속리산힐링', 'serviceTitle': '속리산 숲속 풀빌라', 'optionName': '풀빌라 전체',
      'startDate': day(-2), 'endDate': day(-1), 'headcount': 10, 'price': 540000, 'priceRaw': 540000,
      'reservationStatus': 'CONFIRMED', 'paymentStatus': 'PAID',
    });
    await startLoggedIn(tester);
    expect(await scrollToText(tester, '이용은 어떠셨어요? 리뷰 쓰기'), isTrue);
    await shot(tester, '01_home_review_due');
    expect(await tapText(tester, '이용은 어떠셨어요? 리뷰 쓰기'), isTrue);
    await settle(tester);
    await shot(tester, '02_reservations');
    expect(findTextLoose('리뷰 쓰기'), findsWidgets); // 예약 내역의 리뷰 쓰기 버튼
    expect(find.text('이용 완료'), findsOneWidget); // 이용이 끝난 예약은 "확정"이 아니라 이용 완료 — 사장님 받은 예약(Q320)과 같은 말 (Q352)

    // 리뷰를 쓰고 홈을 다시 열면 진행 중에서 빠진다
    expect(await ApiService.createReview(reservationId: 'mock-res-used', rating: 5, content: '좋았어요'), isTrue);
    await tester.pumpWidget(const SizedBox()); // 앱을 새로 연다 (같은 트리를 다시 그리면 열린 화면이 남는다)
    await startLoggedIn(tester);
    await scrollToText(tester, '내 요청에 맞는 곳');
    await shot(tester, '03_home_after_review');
    expect(findTextLoose('이용은 어떠셨어요? 리뷰 쓰기'), findsNothing);
    expect(findTextLoose('풀빌라 전체'), findsNothing);
    writeQaReport();
  });
}
