import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ════════════════════════════════════════════════
// UserSession — 로그인 사용자 정보 전역 관리
// 🔄 백엔드 연동 시: 로그인 API 응답으로 세팅
// ════════════════════════════════════════════════

// ✅ 찜/게시글 찜 전역 상태
final wishedServiceIds = ValueNotifier<Set<String>>({});
final wishedPostIds    = ValueNotifier<Set<String>>({});

class UserSession {
  UserSession._();
  static final UserSession instance = UserSession._();

  String name  = '김민준';
  String email = 'minzun@gmail.com';
  String phone = '010-1234-5678';
  String birth = '1999.03.15';
  String? token; // 짧게 쓰는 액세스 토큰(JWT, 기본 30분)
  String? refreshToken; // 액세스 토큰이 만료되면 새로 받는 데 쓰는 토큰 (쓸 때마다 새 값으로 교체됨)
  DateTime? accessExpiresAt; // 액세스 토큰 만료 시각 — 만료 직전에 미리 갱신하는 데 쓴다
  int? userId;   // 채팅 메시지 소유자 판별 등에 사용

  // ✅ 로그인 후 세션 세팅 (ApiService.login 성공 후 호출)
  void setUser({
    required String name,
    required String email,
    String? token,
    int? userId,
    String? refreshToken,
    int? expiresInSeconds,
  }) {
    this.name  = name;
    this.email = email;
    this.token = token;
    this.refreshToken = refreshToken;
    accessExpiresAt = expiresInSeconds == null ? null : DateTime.now().add(Duration(seconds: expiresInSeconds));
    if (userId != null) this.userId = userId;
  }

  // ✅ 토큰 갱신 후 새 토큰만 교체 (사용자 정보는 그대로)
  void setTokens({required String token, String? refreshToken, int? expiresInSeconds}) {
    this.token = token;
    if (refreshToken != null) this.refreshToken = refreshToken;
    accessExpiresAt = expiresInSeconds == null ? null : DateTime.now().add(Duration(seconds: expiresInSeconds));
  }

  // ✅ 새로고침/재실행해도 로그인이 유지되도록 브라우저(앱) 저장소에 보관
  // 저장에 실패해도(저장소를 쓸 수 없는 환경) 앱은 계속 동작해야 하므로 오류는 무시한다
  Future<void> persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('session_name', name);
      await prefs.setString('session_email', email);
      await prefs.setString('session_token', token ?? '');
      await _setOrRemove(prefs, 'session_refresh_token', refreshToken);
      if (accessExpiresAt != null) {
        await prefs.setInt('session_access_expires_at', accessExpiresAt!.millisecondsSinceEpoch);
      } else {
        await prefs.remove('session_access_expires_at');
      }
      if (userId != null) {
        await prefs.setInt('session_user_id', userId!);
      }
    } catch (_) {}
  }

  // ✅ 앱 시작 시 저장된 세션 복원 (main.dart)
  void restore(SharedPreferences prefs) {
    final savedToken = prefs.getString('session_token');
    final savedEmail = prefs.getString('session_email');
    if (savedToken == null || savedToken.isEmpty || savedEmail == null) return;
    final expiresAtMillis = prefs.getInt('session_access_expires_at');
    name = prefs.getString('session_name') ?? '';
    email = savedEmail;
    token = savedToken;
    refreshToken = prefs.getString('session_refresh_token');
    accessExpiresAt = expiresAtMillis == null ? null : DateTime.fromMillisecondsSinceEpoch(expiresAtMillis);
    userId = prefs.getInt('session_user_id');
  }

  static Future<void> _setOrRemove(SharedPreferences prefs, String key, String? value) async {
    if (value == null || value.isEmpty) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, value);
    }
  }

  // ✅ 로그아웃 — 앱 전역 상태 전부 초기화
  void clear() {
    name  = '';
    email = '';
    phone = '';
    birth = '';
    token = null;
    refreshToken = null;
    accessExpiresAt = null;
    userId = null;
    wishedServiceIds.value = {};
    wishedPostIds.value = {};
    // ✅ SharedPreferences 세션 삭제 (fire-and-forget)
    SharedPreferences.getInstance().then((prefs) {
      prefs.remove('session_name');
      prefs.remove('session_email');
      prefs.remove('session_token');
      prefs.remove('session_refresh_token');
      prefs.remove('session_access_expires_at');
      prefs.remove('session_user_id');
    }).catchError((_) {});
  }
}
