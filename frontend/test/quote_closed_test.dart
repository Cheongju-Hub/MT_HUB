// 손님 채팅방의 제안이 "마감"인지 — 백엔드 L-05(수락하면 나머지 견적 자동 거절) 배포 전후 모두 맞게 보이는지
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/models.dart';

ChatRoom _room(String id, String? status, {bool guest = true}) => ChatRoom(
      id: id, hostName: 'h$id', hostType: '펜션', lastMessage: '', time: '', color: Colors.white, icon: Icons.home,
      isOnline: false, isGuest: guest, postId: 'p1', quoteStatus: status,
    );

void main() {
  tearDown(() {
    kChatRooms.clear();
    kPosts.clear(); // 테스트 본문이 중간에 실패해도 다음 테스트에 남지 않게
  });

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

  PostData post(String deadline, {String status = 'RECRUITING'}) => PostData(
        id: 'p1', title: '20명 펜션', cat: '펜션', catEmoji: '', loc: '', count: '20명', budget: '', bidCount: 1,
        authorName: '손님', authorBadge: '손님', detail: '', deadline: deadline, tags: const [], bids: const [], status: status,
      );
  String day(int offset) {
    final d = DateTime.now().add(Duration(days: offset));
    return '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';
  }

  test('이용일이 지난 모집 중 요청의 제안은 마감 — 서버가 수락을 막는다', () {
    final b = _room('b', 'PENDING');
    kChatRooms.add(b);
    kPosts.add(post(day(-1)));
    expect(quoteClosedForGuest(b), isTrue);
    expect(quoteClosedReason(b), '이용일이 지나 수락할 수 없는 요청이에요');
    kPosts.clear();
  });

  test('오늘이 이용일이면 아직 수락할 수 있다', () {
    final b = _room('b', 'PENDING');
    kChatRooms.add(b);
    kPosts.add(post(day(0)));
    expect(quoteClosedForGuest(b), isFalse);
    kPosts.clear();
  });

  test('마감 이유: 다른 제안 수락 / 손님이 마감', () {
    final b = _room('b', 'PENDING');
    kChatRooms.addAll([_room('a', 'ACCEPTED'), b]);
    expect(quoteClosedReason(b), '다른 제안을 수락해 마감된 요청이에요');
    kChatRooms.removeWhere((r) => r.id == 'a');
    kPosts.add(post(day(3), status: 'CLOSED'));
    expect(quoteClosedForGuest(b), isTrue);
    expect(quoteClosedReason(b), '마감된 요청이에요');
    kPosts.clear();
  });
}
