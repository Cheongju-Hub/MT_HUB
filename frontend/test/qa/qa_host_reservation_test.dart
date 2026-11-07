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
}
