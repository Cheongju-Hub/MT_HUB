import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/services/api_service.dart';

/// 요청 목록을 받을 때 한 글의 견적 조회만 실패해도 "제안 0개"로 바뀌지 않는다 — 앞서 받은 견적을 쓴다
void main() {
  // 가짜 HTTP로 실서버 경로를 본다 — Mock 모드(MOCK_MODE=true)에서는 HTTP를 타지 않아 건너뛴다
  if (ApiService.isMockMode) return;
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final post = {
    'postId': 100, 'userId': 1, 'userName': '손님', 'title': '20명 펜션 찾아요', 'content': '', 'region': '충북 청주', 'category': 'PENSION',
    'headcount': 20, 'budget': 1000000, 'status': 'RECRUITING', 'createdAt': '2026-11-10T10:00:00',
  };
  http.Response ok(Object data) => http.Response(jsonEncode({'success': true, 'data': data}), 200, headers: {'content-type': 'application/json; charset=utf-8'});

  test('견적 조회 실패 → 앞서 받은 견적 유지', () async {
    kPosts
      ..clear()
      ..add(PostData(id: '100', title: '20명 펜션 찾아요', cat: '펜션', catEmoji: '', loc: '', count: '20명', budget: '100만원', bidCount: 1,
          authorName: '손님', authorBadge: '손님', detail: '', deadline: '', tags: const [],
          bids: const [BidItem(id: '200', hostName: '숲속펜션', badge: '사장님', price: '₩800,000', message: '', time: '', color: Colors.blue)]));
    final posts = await http.runWithClient(ApiService.fetchPosts, () => MockClient((r) async {
          if (r.url.path.endsWith('/posts')) return ok([post]);
          return http.Response('{"success":false,"message":"서버 오류"}', 500);
        }));
    expect(posts.single.bids.map((b) => b.id), ['200']);
    expect(posts.single.bidCount, 1);
    kPosts.clear();
  });

  test('처음 받는 글이면 실패해도 글은 보인다(견적 0)', () async {
    kPosts.clear();
    final posts = await http.runWithClient(ApiService.fetchPosts, () => MockClient((r) async {
          if (r.url.path.endsWith('/posts')) return ok([post]);
          return http.Response('{"success":false,"message":"서버 오류"}', 500);
        }));
    expect(posts.single.title, '20명 펜션 찾아요');
    expect(posts.single.bids, isEmpty);
  });
}
