import '../models/models.dart';
import '../models/user_session.dart';

// ════════════════════════════════════════════════
// API Service Layer — 백엔드 연동 포인트
// ✅ 현재: Future.delayed 목업
// 🔄 교체: 각 메서드를 실제 HTTP 호출로 변경
// ════════════════════════════════════════════════
class ApiService {
//  static const _base = 'https://api.mthub.kr/v1'; // 🔄 실제 백엔드 URL로 교체

  // ── 인증 ──────────────────────────────────────
  /// 🔄 POST /auth/login  { email, password }
  static Future<bool> login(String email, String password) async {
    await Future.delayed(const Duration(milliseconds: 1200));
    // 🔄 실제 연동 시:
    // final res = await http.post(Uri.parse('$_base/auth/login'),
    //   body: {'email': email, 'password': password});
    // return res.statusCode == 200;
    return email.isNotEmpty && password.isNotEmpty;
  }

  /// 🔄 POST /auth/signup  { name, email, password }
  static Future<bool> signUp(String name, String email, String password) async {
    await Future.delayed(const Duration(milliseconds: 1200));
    return true;
  }

  /// 🔄 POST /auth/social  { provider: 'kakao'|'google', token }
  static Future<bool> socialLogin(String provider) async {
    await Future.delayed(const Duration(milliseconds: 900));
    // 🔄 실제 연동: OAuth SDK에서 토큰 받아서 서버 전달
    return true;
  }

  // ── 서비스/탐색 ────────────────────────────────
  /// 🔄 GET /services?category=&q=&sort=
  static Future<List<ServiceItem>> fetchServices() async {
    await Future.delayed(const Duration(milliseconds: 300));
    return kServices; // 🔄 실제 연동 시 JSON 파싱으로 교체
  }

  // ── 게시글 ─────────────────────────────────────
  /// 🔄 GET /posts
  static Future<List<PostData>> fetchPosts() async {
    await Future.delayed(const Duration(milliseconds: 300));
    return kPosts; // 🔄 실제 연동 시 JSON 파싱으로 교체
  }

  /// 🔄 POST /posts  { title, cat, region, headcount, budget, ... }
  static Future<PostData?> createPost(Map<String, String> data) async {
    await Future.delayed(const Duration(milliseconds: 800));
    return null; // 🔄 실제 연동 시 생성된 PostData 반환
  }

  // ── 알림 ──────────────────────────────────────
  /// 🔄 GET /notifications
  static Future<List<NotifItem>> fetchNotifications() async {
    await Future.delayed(const Duration(milliseconds: 300));
    return kNotifs; // 🔄 실제 연동 시 JSON 파싱으로 교체
  }

  /// 🔄 PATCH /notifications/:id/read
  static Future<void> markNotifRead(String id) async {
    await Future.delayed(const Duration(milliseconds: 100));
  }

  // ── 사용자 ────────────────────────────────────
  /// 🔄 GET /users/me
  static Future<Map<String, String>> fetchMe() async {
    await Future.delayed(const Duration(milliseconds: 200));
    return {'name': UserSession.instance.name, 'email': UserSession.instance.email};
  }

  /// 🔄 PATCH /users/me  { name, phone, birth }
  static Future<bool> updateProfile(Map<String, String> data) async {
    await Future.delayed(const Duration(milliseconds: 400));
    return true;
  }

  // ── 찜 ────────────────────────────────────────
  /// 🔄 POST /wishes  { serviceId }
  static Future<void> addWish(String serviceId) async {
    await Future.delayed(const Duration(milliseconds: 100));
  }

  /// 🔄 DELETE /wishes/:serviceId
  static Future<void> removeWish(String serviceId) async {
    await Future.delayed(const Duration(milliseconds: 100));
  }

  // ── 채팅 ──────────────────────────────────────
  /// 🔄 GET /chats
  static Future<List<ChatRoom>> fetchChatRooms() async {
    await Future.delayed(const Duration(milliseconds: 300));
    return kChatRooms; // 🔄 실제 연동 시 JSON 파싱으로 교체
  }

  /// 🔄 POST /chats/:roomId/messages  { text }
  static Future<void> sendMessage(String roomId, String text) async {
    await Future.delayed(const Duration(milliseconds: 100));
  }
}
