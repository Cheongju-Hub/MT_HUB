import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;

/// 팝업으로 OAuth 로그인 창을 열고, 백엔드 콜백이 postMessage로 보내주는
/// 결과(JSON 문자열)를 받아서 반환한다.
/// 성공 시 로그인 데이터 Map, 사용자가 팝업을 그냥 닫으면 null, 실패 시 예외를 던진다.
Future<Map<String, dynamic>?> openOAuthPopup(String url) async {
  final popup = html.window.open(url, 'cheongjuhub_oauth', 'width=480,height=640');

  final completer = Completer<Map<String, dynamic>?>();
  StreamSubscription? messageSub;
  Timer? closeChecker;

  void cleanup() {
    messageSub?.cancel();
    closeChecker?.cancel();
  }

  messageSub = html.window.onMessage.listen((event) {
    final raw = event.data;
    if (raw is! String) return;
    Map<String, dynamic> parsed;
    try {
      parsed = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return; // 우리 메시지가 아님 — 무시
    }
    final type = parsed['type'];
    if (type == 'cheongjuhub-oauth-success') {
      if (!completer.isCompleted) {
        completer.complete(Map<String, dynamic>.from(parsed['data'] as Map));
      }
    } else if (type == 'cheongjuhub-oauth-error') {
      if (!completer.isCompleted) {
        completer.completeError(Exception(parsed['message']?.toString() ?? '소셜 로그인에 실패했어요'));
      }
    }
  });

  closeChecker = Timer.periodic(const Duration(milliseconds: 500), (timer) {
    if (popup.closed ?? true) {
      timer.cancel();
      if (!completer.isCompleted) {
        completer.complete(null); // 사용자가 로그인 없이 창을 닫음
      }
    }
  });

  try {
    return await completer.future;
  } finally {
    cleanup();
  }
}
