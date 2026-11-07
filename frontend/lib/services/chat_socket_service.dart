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
  static const _defaultUrl = String.fromEnvironment('WS_BASE_URL', defaultValue: 'ws://localhost:8080/ws-chat');
  static const _maxRetryDelay = Duration(seconds: 30);

  ChatSocketService({String? url, this.retryDelay = const Duration(seconds: 2)}) : _wsUrl = url ?? _defaultUrl;

  final String _wsUrl;
  final Duration retryDelay;

  /// 끊겼다가 다시 붙었을 때 — 그 사이 놓친 메시지를 REST로 다시 받는 데 쓴다
  void Function()? onReconnected;

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Completer<bool>? _connectedCompleter;
  Future<bool>? _connecting;
  Timer? _retryTimer;
  int _retries = 0;
  bool _connected = false;
  bool _everConnected = false;
  bool _disposed = false;
  int _subIdSeq = 0;
  final Map<String, void Function(Map<String, dynamic>)> _handlers = {}; // destination -> callback

  /// 연결만 수행 (구독은 별도). 실패해도 조용히 무시 — REST 기반 기능은 그대로 동작.
  /// 구독이 남아 있으면 실패하거나 끊겨도 스스로 다시 시도한다.
  Future<bool> connect() {
    if (_connected) return Future.value(true);
    if (ApiService.isMockMode || _disposed) return Future.value(false); // Mock 모드에는 서버가 없다
    return _connecting ??= _open().whenComplete(() => _connecting = null);
  }

  /// 앱이 화면으로 돌아왔을 때 — 끊겨 있으면 기다리지 않고 바로 다시 붙는다
  void resume() {
    if (_connected || _handlers.isEmpty) return;
    _retryTimer?.cancel();
    _retryTimer = null;
    _retries = 0;
    connect();
  }

  Future<bool> _open() async {
    _closeChannel();
    final completer = _connectedCompleter = Completer<bool>();
    // 연결할 때만 토큰을 확인하므로, 만료됐거나 곧 만료될 토큰이면 먼저 새로 받아 둔다
    await ApiService.ensureFreshToken();
    if (_disposed) return false;
    try {
      final channel = _channel = WebSocketChannel.connect(Uri.parse(_wsUrl));
      unawaited(channel.ready.then<void>((_) {}, onError: (_) {})); // 연결 실패는 아래 스트림의 onError가 처리한다
      _sub = channel.stream.listen(
        _handleFrame,
        onError: (_) => _onClosed(channel),
        onDone: () => _onClosed(channel),
        cancelOnError: true,
      );
      final token = UserSession.instance.token;
      _sendFrame('CONNECT', {
        'accept-version': '1.2',
        'host': Uri.parse(_wsUrl).host,
        if (token != null) 'Authorization': 'Bearer $token',
      });
      final ok = await completer.future.timeout(const Duration(seconds: 5), onTimeout: () => false);
      if (!ok) _scheduleRetry();
      return ok;
    } catch (_) {
      _completeConnect(false);
      _scheduleRetry();
      return false;
    }
  }

  void _onClosed(WebSocketChannel channel) {
    if (!identical(channel, _channel)) return; // 이미 새 연결로 바뀐 뒤의 옛 소켓
    _connected = false;
    _completeConnect(false);
    _scheduleRetry();
  }

  /// 2초, 4초, 8초… 간격으로 다시 시도한다 (최대 30초). 구독이 없거나 로그아웃했으면 멈춘다
  void _scheduleRetry() {
    if (_disposed || _connected || _handlers.isEmpty || _retryTimer != null) return;
    if (UserSession.instance.token == null) return;
    final delay = retryDelay * (1 << _retries.clamp(0, 5));
    _retries++;
    _retryTimer = Timer(delay < _maxRetryDelay ? delay : _maxRetryDelay, () {
      _retryTimer = null;
      connect();
    });
  }

  void _closeChannel() {
    _sub?.cancel();
    _sub = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
  }

  /// 편의 메서드 — 연결 후 바로 채팅방 하나 구독 (기존 호출부 호환용)
  Future<void> connectAndSubscribe(String chatroomId, void Function(Map<String, dynamic>) onMessage) async {
    // 연결이 되면 등록된 구독을 모두 보내므로, 먼저 등록해 두면 재연결에도 그대로 이어진다
    _handlers['/topic/chatrooms/$chatroomId'] = onMessage;
    await connect();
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
        _retries = 0;
        _completeConnect(true);
        // ✅ CONNECT 이전에 등록된 구독 요청을 연결 완료 시점에 일괄 전송
        for (final destination in _handlers.keys) {
          _sendSubscribe(destination);
        }
        if (_everConnected) onReconnected?.call();
        _everConnected = true;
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
    try {
      _channel?.sink.add(buf.toString());
    } catch (_) {
      // 끊긴 소켓에 쓴 경우 — 재연결이 처리한다
    }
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
    _disposed = true;
    _connected = false;
    _retryTimer?.cancel();
    _retryTimer = null;
    _handlers.clear();
    _closeChannel();
  }
}

class _StompFrame {
  final String command;
  final Map<String, String> headers;
  final String body;
  _StompFrame(this.command, this.headers, this.body);
}
