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
  String? token; // JWT 토큰
  int? userId;   // 채팅 메시지 소유자 판별 등에 사용

  // ✅ 로그인 후 세션 세팅 (ApiService.login 성공 후 호출)
  void setUser({required String name, required String email, String? token, int? userId}) {
    this.name  = name;
    this.email = email;
    this.token = token;
    if (userId != null) this.userId = userId;
  }

  // ✅ 로그아웃 — 앱 전역 상태 전부 초기화
  void clear() {
    name  = '';
    email = '';
    phone = '';
    birth = '';
    token = null;
    userId = null;
    wishedServiceIds.value = {};
    wishedPostIds.value = {};
    // ✅ SharedPreferences 세션 삭제 (fire-and-forget)
    SharedPreferences.getInstance().then((prefs) {
      prefs.remove('session_name');
      prefs.remove('session_email');
      prefs.remove('session_token');
      prefs.remove('session_user_id');
    });
  }
}


