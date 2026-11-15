import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/services/api_service.dart';

/// 알림 읽음은 앱 전체가 보는 kNotifs에 남는다 — 홈 종 배지가 줄고, 채팅방을 열면 그 방 메시지 알림이 읽음이 된다
void main() {
  NotifItem n(String id, {String? room}) => NotifItem(id: id, type: 'chat', title: 't', body: '', time: '방금', isRead: false,
      kind: room == null ? 'QUOTE_RECEIVED' : 'MESSAGE_RECEIVED', targetType: room == null ? 'POST' : 'CHAT_ROOM', targetId: room ?? 'p1');

  setUp(() => kNotifs..clear()..addAll([n('a'), n('b', room: '7'), n('c', room: '7'), n('d', room: '8')]));

  test('한 방을 열면 그 방 메시지 알림만 읽음', () {
    final before = notifsRevision.value;
    ApiService.markNotifsRead((x) => x.targetType == 'CHAT_ROOM' && x.targetId == '7');
    expect(kNotifs.where((x) => !x.isRead).map((x) => x.id), ['a', 'd']);
    expect(notifsRevision.value, before + 1);
  });

  test('모두 읽음 → 안 읽은 수 0, 바뀐 게 없으면 신호도 없다', () {
    ApiService.markNotifsRead((_) => true);
    expect(kNotifs.where((x) => !x.isRead), isEmpty);
    final before = notifsRevision.value;
    ApiService.markNotifsRead((_) => true);
    expect(notifsRevision.value, before);
  });
}
