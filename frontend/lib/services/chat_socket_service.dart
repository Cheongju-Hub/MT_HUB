import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/user_session.dart';
import 'api_service.dart';

// ════════════════════════════════════════════════
// 채팅 실시간 수신 — STOMP over WebSocket 최소 구현
// (stomp_dart_client 등 외부 라이브러리 없이 web_socket_channel 위에 직접 프레이밍)
// 백엔드: /ws-chat 엔드포인트
//   - /topic/chatrooms/{id}   : 그 채팅방을 열어둔 사람에게 브로드캐스트
//   - /user/queue/messages    : 로그인한 사용자 개인 큐 — 채팅 목록 실시간 미리보기 갱신용
// ════════════════════════════════════════════════
class ChatSocketService {
  // ✅ 배포 시 --dart-define=WS_BASE_URL=wss://<백엔드 도메인>/ws-chat 로 오버라이드
  // (https로 서빙되는 프론트에서는 반드시 wss:// — ws://는 혼합 콘텐츠로 브라우저가 차단함)
  static const _wsUrl = String.fromEnvironment('WS_BASE_URL', defaultValue: 'ws://localhost:8080/ws-chat');

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Completer<bool>? _connectedCompleter;
  bool _connected = false;
  int _subIdSeq = 0;
  final Map<String, void Function(Map<String, dynamic>)> _handlers = {}; // destination -> callback

  /// 연결만 수행 (구독은 별도). 실패해도 조용히 무시 — REST 기반 기능은 그대로 동작.
  Future<bool> connect() async {
    if (_connected) return true;
    if (ApiService.isMockMode) return false; // Mock 모드에는 서버가 없다 — 채팅은 REST(Mock) 경로로 동작

    _connectedCompleter = Completer<bool>();
    // 연결할 때만 토큰을 확인하므로, 만료됐거나 곧 만료될 토큰이면 먼저 새로 받아 둔다
    await ApiService.ensureFreshToken();
    try {
      _channel = WebSocketChannel.connect(Uri.parse(_wsUrl));
      _sub = _channel!.stream.listen(
        _handleFrame,
        onError: (_) => _completeConnect(false),
        onDone: () => _completeConnect(false),
        cancelOnError: true,
      );
      final token = UserSession.instance.token;
      _sendFrame('CONNECT', {
        'accept-version': '1.2',
        'host': Uri.parse(_wsUrl).host,
        if (token != null) 'Authorization': 'Bearer $token',
      });
      return await _connectedCompleter!.future.timeout(const Duration(seconds: 5), onTimeout: () => false);
    } catch (_) {
      _completeConnect(false);
      return false;
    }
  }

  /// 편의 메서드 — 연결 후 바로 채팅방 하나 구독 (기존 호출부 호환용)
  Future<void> connectAndSubscribe(String chatroomId, void Function(Map<String, dynamic>) onMessage) async {
    final ok = await connect();
    if (ok) subscribe('/topic/chatrooms/$chatroomId', onMessage);
  }

  void subscribe(String destination, void Function(Map<String, dynamic>) onMessage) {
    _handlers[destination] = onMessage;
    if (_connected) _sendSubscribe(destination);
  }

  void unsubscribe(String destination) {
    _handlers.remove(destination);
  }

  void _sendSubscribe(String destination) {
    _subIdSeq++;
    _sendFrame('SUBSCRIBE', {'id': 'sub-$_subIdSeq', 'destination': destination});
  }

  void _completeConnect(bool ok) {
    if (_connectedCompleter != null && !_connectedCompleter!.isCompleted) {
      _connectedCompleter!.complete(ok);
    }
  }

  void _handleFrame(dynamic raw) {
    final frame = _parseFrame(raw as String);
    switch (frame.command) {
      case 'CONNECTED':
        _connected = true;
        _completeConnect(true);
        // ✅ CONNECT 이전에 등록된 구독 요청을 연결 완료 시점에 일괄 전송
        for (final destination in _handlers.keys) {
          _sendSubscribe(destination);
        }
      case 'MESSAGE':
        final destination = frame.headers['destination'];
        final handler = destination != null ? _handlers[destination] : null;
        if (handler == null) return;
        try {
          handler(jsonDecode(frame.body) as Map<String, dynamic>);
        } catch (_) {
          // 파싱 실패한 프레임은 조용히 무시
        }
      case 'ERROR':
        _completeConnect(false);
    }
  }

  /// 실시간 전송 — 연결 안 돼 있으면 false를 반환해 호출부가 REST로 폴백하도록 함
  bool sendMessage(String chatroomId, String content) {
    if (!_connected) return false;
    _sendFrame(
      'SEND',
      {'destination': '/app/chatrooms/$chatroomId/messages', 'content-type': 'application/json'},
      body: jsonEncode({'content': content}),
    );
    return true;
  }

  void _sendFrame(String command, Map<String, String> headers, {String body = ''}) {
    final buf = StringBuffer()..write('$command\n');
    headers.forEach((k, v) => buf.write('$k:$v\n'));
    buf.write('\n');
    buf.write(body);
    buf.write('\x00');
    _channel?.sink.add(buf.toString());
  }

  _StompFrame _parseFrame(String raw) {
    final clean = raw.endsWith('\x00') ? raw.substring(0, raw.length - 1) : raw;
    final lines = clean.split('\n');
    final command = lines.isNotEmpty ? lines.first : '';
    final headers = <String, String>{};
    int i = 1;
    for (; i < lines.length; i++) {
      if (lines[i].isEmpty) { i++; break; }
      final idx = lines[i].indexOf(':');
      if (idx > 0) headers[lines[i].substring(0, idx)] = lines[i].substring(idx + 1);
    }
    final body = i <= lines.length ? lines.sublist(i.clamp(0, lines.length)).join('\n') : '';
    return _StompFrame(command, headers, body);
  }

  void dispose() {
    _connected = false;
    _handlers.clear();
    _sub?.cancel();
    try { _channel?.sink.close(); } catch (_) {}
  }
}

class _StompFrame {
  final String command;
  final Map<String, String> headers;
  final String body;
  _StompFrame(this.command, this.headers, this.body);
}
