// 채팅방 — 날짜 구분선, 전송, 같은 호스트의 다른 글 구분 (Mock 모드 전용)
// flutter test test/qa/qa_chat_room_test.dart --dart-define=MOCK_MODE=true --timeout 60s
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/screens/chat_room_page.dart';
import 'package:space_hub/services/api_service.dart';

ChatRoom _room(String id) => ChatRoom(
  id: id, hostName: '청주 펜션', hostType: '펜션', lastMessage: '', time: '방금',
  color: Colors.blue, icon: Icons.home, isOnline: false,
);

void main() {
  String ago(int days) => DateTime.now().subtract(Duration(days: days)).toIso8601String().substring(0, 10);

  testWidgets('메시지 날짜가 바뀌는 곳마다 구분선이 나온다', (tester) async {
    ApiService.mockPutMessages('room-a', [
      {'isMe': false, 'text': '그제 메시지', 'time': '오전 9:00', 'date': ago(2)},
      {'isMe': true, 'text': '어제 메시지', 'time': '오전 9:00', 'date': ago(1)},
      {'isMe': false, 'text': '어제 또', 'time': '오전 10:00', 'date': ago(1)},
    ]);
    await tester.pumpWidget(MaterialApp(home: ChatRoomPage(room: _room('room-a'), onBack: () {})));
    await tester.pump(const Duration(seconds: 1));
    final d = DateTime.now().subtract(const Duration(days: 2));
    expect(find.text('어제'), findsOneWidget);
    expect(find.textContaining('${d.month}월 ${d.day}일'), findsOneWidget);
    expect(find.text('오늘'), findsNothing);

    await tester.enterText(find.byType(TextField), '오늘 보낸 말');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('오늘 보낸 말'), findsOneWidget);
    expect(find.text('오늘'), findsOneWidget);
  });
}
