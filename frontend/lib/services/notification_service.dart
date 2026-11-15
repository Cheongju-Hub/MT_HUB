import 'dart:async';
import '../models/models.dart';
import 'api_service.dart';
import 'chat_socket_service.dart';

// ════════════════════════════════════════════════
// 실시간 알림 수신 — 새 알림이 오면 ApiService.incomingNotifs로 흘려보낸다
//  1) 소켓: 기존 /ws-chat STOMP 연결에서 /user/queue/notifications 개인 큐 구독
//  2) 폴링: 소켓이 안 붙는 환경 대비, 30초마다 GET /notifications 로 새 알림 확인
//  · Mock 모드에서는 둘 다 끄고, ApiService가 직접 시뮬레이션 알림을 흘려보낸다.
//  · 명세: docs/ai_pick_api.md
// ════════════════════════════════════════════════
class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();

  static const _queue = '/user/queue/notifications';
  static const _pollInterval = Duration(seconds: 30);

  ChatSocketService _socket = ChatSocketService();
  final _seen = <String>{};
  Timer? _poll;
  bool _started = false;
  int _generation = 0; // stop()마다 올라간다 — 로그아웃 중에 끝난 start()가 타이머를 새로 만들지 않게(다음 로그인에 폴링이 두 겹이 됐다)

  Future<void> start() async {
    if (_started || ApiService.isMockMode) return;
    _started = true;
    final generation = _generation;

    // 지금 이미 있는 알림은 "새 알림"이 아니므로 먼저 기록만 해둔다
    try {
      _seen.addAll((await ApiService.fetchNotifications()).map((n) => n.id));
    } catch (_) {}
    if (generation != _generation) return;

    _socket.subscribe(_queue, (m) => _emit(ApiService.notifFromServer(m)));
    await _socket.connect();
    if (generation != _generation) return;
    _poll?.cancel();
    _poll = Timer.periodic(_pollInterval, (_) => _checkNew());
  }

  Future<void> _checkNew() async {
    try {
      final list = await ApiService.fetchNotifications();
      // 오래된 것부터 흘려보내야 배너가 최신 알림으로 끝난다
      for (final n in list.reversed) {
        if (!n.isRead) _emit(n);
      }
    } catch (_) {}
  }

  void _emit(NotifItem n) {
    if (!_seen.add(n.id)) return; // 소켓과 폴링이 같은 알림을 두 번 주지 않게
    ApiService.incomingNotifs.add(n);
  }

  void stop() {
    _generation++;
    _poll?.cancel();
    _poll = null;
    _socket.dispose();
    _socket = ChatSocketService(); // 다음 로그인에서 새로 연결한다
    _seen.clear();
    _started = false;
  }
}
