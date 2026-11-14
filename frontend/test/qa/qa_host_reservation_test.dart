// 호스트 받은 예약 — 확정·거절·취소 (Mock 모드 전용)
// flutter test test/qa/qa_host_reservation_test.dart --dart-define=MOCK_MODE=true --timeout 60s
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/user_session.dart';
import 'package:space_hub/screens/host_reservations_page.dart';
import 'package:space_hub/services/api_service.dart';

void main() {
  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // 받은 예약 시연 데이터는 Mock 데모 계정에만 있다
    UserSession.instance.setUser(name: '데모 사용자', email: 'demo@spacehub.local', token: 'mock', userId: 1);
    await tester.pumpWidget(MaterialApp(home: HostReservationsPage(onBack: () {})));
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('대기 예약을 확정하면 처리한 예약으로 옮겨 간다', (tester) async {
    await open(tester);
    expect(find.text('확정 대기중'), findsOneWidget);
    expect(find.text('예약 확정하기'), findsNWidgets(2));

    await tester.tap(find.text('예약 확정하기').first);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('예약 확정하기'), findsOneWidget);
    expect(find.text('처리한 예약'), findsOneWidget);

    final list = await ApiService.fetchHostReservations();
    expect(list.where((r) => r['reservationStatus'] == 'PENDING').length, 1);
    // 견적 수락으로 확정됐지만 아직 결제 전인 예약은 '확정됨'이 아니라 '손님 결제 대기'
    await tester.scrollUntilVisible(find.text('손님 결제 대기'), 300);
    expect(find.text('손님 결제 대기'), findsOneWidget);
    // 견적 수락 예약은 요청 제목이 두 줄 나오지 않고, 어떻게 생긴 예약인지 보인다 (서버가 제목을 서비스·옵션 둘 다에 줌)
    expect(find.text('경영학과 MT 30명 펜션 찾아요'), findsOneWidget);
    expect(find.text('견적 수락으로 생긴 예약'), findsOneWidget);
    expect(find.text('청주 숲속 독채 펜션'), findsWidgets); // 데모 계정 본인 서비스의 예약
  });

  testWidgets('대기 예약을 거절하면 취소 상태가 된다', (tester) async {
    await open(tester);
    await tester.tap(find.text('거절').first);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1)); // 환불 미리보기가 그려지기를 기다린다
    await tester.tap(find.widgetWithText(TextButton, '거절하기'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 3));
    final list = await ApiService.fetchHostReservations();
    expect(list.where((r) => r['reservationStatus'] == 'CANCELLED').length, 1);
    expect(tester.takeException(), isNull);
  });

  // 전시 APK 점검(11/15): 이용이 끝난 결제 완료 예약(시연 리뷰 장면)에도 "예약 취소"가 있었다 — 서버가 막아 오류만 남
  testWidgets('이용이 끝난 예약은 이용 완료로 보이고 취소 버튼이 없다', (tester) async {
    String day(int after) => DateTime.now().add(Duration(days: after)).toIso8601String().substring(0, 10);
    ApiService.mockPutHostReservation({
      'reservationId': 'mock-host-res-past', 'guestName': '김지난', 'serviceTitle': '청주 숲속 독채 펜션', 'optionName': '독채 전체 (복층)',
      'startDate': day(-2), 'endDate': day(-1), 'headcount': 10, 'price': 250000, 'reservationStatus': 'CONFIRMED', 'paymentStatus': 'PAID',
    });
    await open(tester);
    await tester.scrollUntilVisible(find.text('김지난'), 300);
    await tester.pump(const Duration(milliseconds: 300));
    final card = find.ancestor(of: find.text('김지난'), matching: find.byType(Column)).first;
    expect(find.descendant(of: card, matching: find.text('이용 완료')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('예약 취소')), findsNothing);
    // 아직 이용 전인 확정 예약은 그대로 취소할 수 있다
    expect(find.text('예약 취소', skipOffstage: false), findsWidgets);
  });
}
