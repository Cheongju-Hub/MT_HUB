// 손님 채팅방의 제안이 "마감"인지 — 백엔드 L-05(수락하면 나머지 견적 자동 거절) 배포 전후 모두 맞게 보이는지
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/models.dart';

ChatRoom _room(String id, String? status, {bool guest = true}) => ChatRoom(
      id: id, hostName: 'h$id', hostType: '펜션', lastMessage: '', time: '', color: Colors.white, icon: Icons.home,
      isOnline: false, isGuest: guest, postId: 'p1', quoteStatus: status,
    );

void main() {
  tearDown(kChatRooms.clear);

  test('다른 제안을 수락하면 고르지 않은 PENDING 견적은 마감 (L-05 배포 전)', () {
    final b = _room('b', 'PENDING');
    kChatRooms.addAll([_room('a', 'ACCEPTED'), b]);
    expect(quoteClosedForGuest(b), isTrue);
  });

  test('자동 거절된 REJECTED 견적도 손님에게는 마감 (L-05 배포 후)', () {
    final b = _room('b', 'REJECTED');
    kChatRooms.addAll([_room('a', 'ACCEPTED'), b]);
    expect(quoteClosedForGuest(b), isTrue);
  });

  test('수락한 제안이 없을 때 손님이 거절한 견적은 거절 그대로', () {
    final b = _room('b', 'REJECTED');
    kChatRooms.addAll([_room('a', 'PENDING'), b]);
    expect(quoteClosedForGuest(b), isFalse);
  });

  test('사장님 방에는 마감 판정을 쓰지 않는다', () {
    final b = _room('b', 'REJECTED', guest: false);
    kChatRooms.addAll([_room('a', 'ACCEPTED'), b]);
    expect(quoteClosedForGuest(b), isFalse);
  });
}
