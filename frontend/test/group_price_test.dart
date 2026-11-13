// 요청서 "예상 금액" — 인원이 많으면 객실·차량 여러 개 기준 (11/14 시세 단위)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/models.dart';

ServiceItem _svc(String id, List<(int, int)> options, {String cat = '펜션'}) => ServiceItem(
      id: id, title: 't$id', location: '', price: '', score: '0', reviewCount: '0', tag: '', tagColor: Colors.white, cardColor: Colors.white, icon: Icons.home,
      category: cat, chips: const [], hostName: 'h$id', hostBadge: '', description: '', highlights: const [], reviews: const [],
      options: [for (final (p, c) in options) ServiceOptionData(id: '$id-$p', name: 'o', price: p, capacity: c)],
    );

void main() {
  final d = DateTime(2026, 12, 20);
  test('20명이면 8인실은 3개, 30인 독채는 1개 — 서비스마다 싼 쪽, 그 중간값', () {
    final r = groupPriceEstimate('펜션', [
      _svc('a', [(200000, 8), (900000, 30)]), // 8인실 ×3 = 60만 < 독채 90만 → 60만
      _svc('b', [(800000, 30)]),               // 80만
      _svc('c', [(1000000, 40)]),              // 100만
    ], 20, d, d.add(const Duration(days: 1)))!;
    expect(r.median, 800000);
    expect(r.services, 3);
  });

  test('2박이면 두 배, 다른 카테고리와 가격 없는 옵션은 뺀다', () {
    final r = groupPriceEstimate('펜션', [
      _svc('a', [(500000, 30), (0, 30)]),
      _svc('bus', [(300000, 45)], cat: '전세버스'),
    ], 20, d, d.add(const Duration(days: 2)))!;
    expect(r.median, 1000000);
    expect(r.services, 1);
  });

  test('등록된 곳이 없으면 null', () {
    expect(groupPriceEstimate('펜션', const [], 20, d, d), isNull);
  });
}
