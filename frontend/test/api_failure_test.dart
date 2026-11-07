// 서버가 꺼졌거나 응답이 없을 때 — 화면이 기다리기만 하지 않고 안내 문구로 끝나야 한다 (실서버 모드 전용)
// flutter test test/api_failure_test.dart
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:space_hub/services/api_service.dart';

void main() {
  final skip = ApiService.isMockMode;

  test('연결이 끊기면 알아볼 수 있는 안내로 바뀐다', () async {
    final client = MockClient((_) => Future.error(http.ClientException('connection refused')));
    await http.runWithClient(() async {
      await expectLater(ApiService.fetchPosts(), throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('서버에 연결하지 못했어요'))));
    }, () => client);
  }, skip: skip);

  test('동시에 부른 같은 조회는 서버에 한 번만 보낸다', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response('{"success":true,"data":[]}', 200);
    });
    await http.runWithClient(() async {
      await Future.wait([ApiService.fetchPosts(), ApiService.fetchPosts(), ApiService.fetchPosts()]);
      expect(calls, 1);
      await ApiService.fetchPosts(); // 끝난 뒤의 조회는 새로 보낸다
      expect(calls, 2);
    }, () => client);
  }, skip: skip);

  test('응답이 오지 않으면 15초 뒤 포기한다', () {
    final client = MockClient((_) => Completer<http.Response>().future);
    fakeAsync((clock) {
      Object? error;
      http.runWithClient(() => ApiService.fetchPosts().then<void>((_) {}, onError: (Object e) => error = e), () => client);
      clock.elapse(const Duration(seconds: 14));
      expect(error, isNull);
      clock.elapse(const Duration(seconds: 2));
      expect(error, isA<ApiException>());
    });
  }, skip: skip);
}
