// 서버가 실패했을 때 "내역 없음"이 아니라 실패와 다시 시도를 보여주는지 (실서버 모드 전용)
// flutter test test/qa/qa_error_states_test.dart --timeout 60s
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/screens/host_quotes_page.dart';
import 'package:space_hub/screens/host_reservations_page.dart';
import 'package:space_hub/screens/notification_page.dart';
import 'package:space_hub/services/api_service.dart';

void main() {
  final skip = ApiService.isMockMode;

  Future<void> expectError(WidgetTester tester, Widget page, String message) async {
    await tester.pumpWidget(MaterialApp(home: page));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(message), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);
  }

  testWidgets('보낸 견적', (t) => expectError(t, HostQuotesPage(onBack: () {}), '보낸 견적을 불러오지 못했어요'), skip: skip);
  testWidgets('받은 예약', (t) => expectError(t, HostReservationsPage(onBack: () {}), '받은 예약을 불러오지 못했어요'), skip: skip);
  testWidgets('알림', (t) => expectError(t, NotificationPage(onBack: () {}), '알림을 불러오지 못했어요'), skip: skip);
}
