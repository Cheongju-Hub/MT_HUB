// 소켓이 끊겨도 스스로 다시 붙는지 — 진짜 WebSocket 서버를 띄워 확인한다 (실서버 모드 전용)
// flutter test test/chat_socket_reconnect_test.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/user_session.dart';
import 'package:space_hub/services/api_service.dart';
import 'package:space_hub/services/chat_socket_service.dart';

const _dest = '/topic/chatrooms/1';

/// CONNECT에 CONNECTED로 답하고 SUBSCRIBE를 기록하는 최소 STOMP 서버
class _FakeStomp {
  final _subscribes = StreamController<WebSocket>.broadcast();
  late final HttpServer _server;
  WebSocket? current;
  int connections = 0;

  String get url => 'ws://127.0.0.1:${_server.port}/ws-chat';

  Future<void> start() async {
    _server = await HttpServer.bind('127.0.0.1', 0);
    _server.listen((req) async {
      final ws = await WebSocketTransformer.upgrade(req);
      connections++;
      current = ws;
      ws.listen((raw) {
        final text = raw as String;
        if (text.startsWith('CONNECT')) ws.add('CONNECTED\nversion:1.2\n\n\x00');
        if (text.startsWith('SUBSCRIBE')) _subscribes.add(ws);
      });
    });
  }

  Future<void> nextSubscribe() => _subscribes.stream.first.timeout(const Duration(seconds: 5));

  void message(String body) => current!.add('MESSAGE\ndestination:$_dest\n\n$body\x00');

  Future<void> stop() => _server.close(force: true);
}

void main() {
  final skip = ApiService.isMockMode;
  late _FakeStomp server;

  setUp(() async {
    server = _FakeStomp();
    await server.start();
    UserSession.instance.token = 'test-token';
  });

  tearDown(() async {
    UserSession.instance.token = null;
    await server.stop();
  });

  test('끊기면 다시 연결하고 구독을 복구해 메시지를 계속 받는다', () async {
    final socket = ChatSocketService(url: server.url, retryDelay: const Duration(milliseconds: 50));
    addTearDown(socket.dispose);
    final received = <String>[];
    var reconnected = 0;
    socket.onReconnected = () => reconnected++;

    final subscribed = server.nextSubscribe();
    await socket.connectAndSubscribe('1', (m) => received.add(m['content'] as String));
    await subscribed;
    expect(reconnected, 0);

    final again = server.nextSubscribe();
    await server.current!.close();
    await again;
    expect(server.connections, 2);
    expect(reconnected, 1);

    server.message('{"content":"다시 받은 메시지"}');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(received, ['다시 받은 메시지']);
  }, skip: skip);

  test('처음 연결에 실패해도 서버가 살아나면 붙는다', () async {
    final url = server.url;
    final port = int.parse(url.split(':').last.split('/').first);
    await server.stop();
    final socket = ChatSocketService(url: url, retryDelay: const Duration(milliseconds: 50));
    addTearDown(socket.dispose);
    await socket.connectAndSubscribe('1', (_) {});

    final late = await HttpServer.bind('127.0.0.1', port);
    addTearDown(() => late.close(force: true));
    final subscribed = Completer<void>();
    late.listen((req) async {
      final ws = await WebSocketTransformer.upgrade(req);
      ws.listen((raw) {
        if ((raw as String).startsWith('CONNECT')) ws.add('CONNECTED\nversion:1.2\n\n\x00');
        if (raw.startsWith('SUBSCRIBE') && !subscribed.isCompleted) subscribed.complete();
      });
    });
    await subscribed.future.timeout(const Duration(seconds: 5));
  }, skip: skip);

  test('종료하면 다시 연결하지 않는다', () async {
    final socket = ChatSocketService(url: server.url, retryDelay: const Duration(milliseconds: 50));
    final subscribed = server.nextSubscribe();
    await socket.connectAndSubscribe('1', (_) {});
    await subscribed;
    socket.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(server.connections, 1);
  }, skip: skip);
}
