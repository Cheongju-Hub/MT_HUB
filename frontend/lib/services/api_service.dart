import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/user_session.dart';
import 'oauth/oauth_popup.dart';

// ════════════════════════════════════════════════
// API Service Layer — 백엔드 연동 포인트
// 실제 연동됨: 인증(+소셜 로그인), 알림, 게시글+견적(입찰), 견적 수락, 서비스 탐색,
//            찜, 채팅방+메시지, 예약, 리뷰, 비밀번호 변경, 알림 설정, 사진 업로드
// ════════════════════════════════════════════════

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}

class ApiService {
  // ✅ 배포 시 --dart-define=API_BASE_URL=https://<백엔드 도메인>/api 로 오버라이드
  static const _base = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://localhost:8080/api');

  /// ✅ 세션 만료(401) 감지 시 호출 — main.dart에서 로그인 화면 강제 이동 콜백을 등록
  static VoidCallback? onSessionExpired;
  static bool _sessionExpiredHandled = false;

  static Map<String, String> _headers() {
    final headers = {'Content-Type': 'application/json; charset=utf-8'};
    final token = UserSession.instance.token;
    if (token != null) headers['Authorization'] = 'Bearer $token';
    return headers;
  }

  static void _handleSessionExpired() {
    if (_sessionExpiredHandled) return; // 동시 다발 요청이 전부 401 나도 한 번만 처리
    _sessionExpiredHandled = true;
    UserSession.instance.clear();
    onSessionExpired?.call();
  }

  static Future<dynamic> _request(String method, String path, {Map<String, dynamic>? body}) async {
    final uri = Uri.parse('$_base$path');
    final headers = _headers();
    late http.Response res;
    switch (method) {
      case 'GET':
        res = await http.get(uri, headers: headers);
      case 'POST':
        res = await http.post(uri, headers: headers, body: body != null ? jsonEncode(body) : null);
      case 'PATCH':
        res = await http.patch(uri, headers: headers, body: body != null ? jsonEncode(body) : null);
      case 'PUT':
        res = await http.put(uri, headers: headers, body: body != null ? jsonEncode(body) : null);
      case 'DELETE':
        res = await http.delete(uri, headers: headers);
      default:
        throw ApiException('지원하지 않는 요청이에요');
    }
    if (res.statusCode == 401 && UserSession.instance.token != null) {
      _handleSessionExpired();
      throw ApiException('세션이 만료됐어요. 다시 로그인해주세요.');
    }
    Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException('서버 응답을 처리하지 못했어요');
    }
    if (decoded['success'] == true) return decoded['data'];
    throw ApiException(decoded['message'] as String? ?? '요청에 실패했어요');
  }

  // ── 공통 포맷 헬퍼 ────────────────────────────
  static String _formatWon(int amount) =>
      amount.toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');

  static String _formatIsoDate(String iso) => iso.replaceAll('-', '.');

  static String _formatDate(String isoDateTime) {
    final datePart = isoDateTime.length >= 10 ? isoDateTime.substring(0, 10) : isoDateTime;
    return datePart.replaceAll('-', '.');
  }

  static String _relativeTime(String isoDateTime) {
    final dt = DateTime.tryParse(isoDateTime);
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return '방금';
    if (diff.inMinutes < 60) return '${diff.inMinutes}분 전';
    if (diff.inHours < 24) return '${diff.inHours}시간 전';
    if (diff.inDays == 1) return '어제';
    return '${diff.inDays}일 전';
  }

  static String _formatTimeOfDay(String isoDateTime) {
    final dt = DateTime.tryParse(isoDateTime);
    if (dt == null) return '';
    final hh = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final mm = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? '오후' : '오전';
    return '$ampm $hh:$mm';
  }

  static String _isoDate(DateTime d) => d.toIso8601String().split('T').first;

  // ── 카테고리 매핑 (백엔드 지원: PENSION/CHARTER_BUS/RESTAURANT/WORKSHOP/PARTY_ROOM) ──
  // 화면의 한글 이름 → 백엔드 enum. 백엔드는 이 5개 값만 받는다 (옛 ACCOMMODATION/BUS/EQUIPMENT/CATERING/ETC 는 400)
  static const _categoryToBackend = {
    '숙소': 'PENSION',
    '버스': 'CHARTER_BUS',
    '케이터링': 'RESTAURANT',
    // 새 카테고리 이름도 같은 규칙으로 허용
    '펜션': 'PENSION', '전세버스': 'CHARTER_BUS', '식당': 'RESTAURANT', '워크숍': 'WORKSHOP', '파티룸': 'PARTY_ROOM',
  };

  /// 등록 가능한 카테고리인지 (장비/액티비티/포토/기타는 새 카테고리에 대응이 없어 등록할 수 없음)
  static bool isSupportedCategory(String? label) => _categoryToBackend.containsKey(label);

  static String unsupportedCategoryMessage(String? label) =>
      '"${label ?? ''}" 카테고리는 더 이상 등록할 수 없어요. 숙소, 버스, 케이터링 중에서 선택해주세요.';

  static String _backendCategory(String? label) {
    final value = _categoryToBackend[label];
    if (value == null) throw ApiException(unsupportedCategoryMessage(label));
    return value;
  }

  /// 예외를 사용자에게 보여줄 문장으로 바꾼다 (서버가 준 message 우선, 네트워크 오류 등은 기본 문구)
  static String errorMessage(Object e, {String fallback = '요청을 처리하지 못했어요. 잠시 후 다시 시도해주세요.'}) =>
      e is ApiException ? e.message : fallback;

  static const _catLabels = {
    'PENSION': '숙소', 'CHARTER_BUS': '버스', 'RESTAURANT': '케이터링', 'WORKSHOP': '워크숍', 'PARTY_ROOM': '파티룸',
  };
  static const _catEmojis = {
    'PENSION': '🏠', 'CHARTER_BUS': '🚌', 'RESTAURANT': '🍖', 'WORKSHOP': '🎤', 'PARTY_ROOM': '🎉',
  };
  static String _catLabel(String backend) => _catLabels[backend] ?? '기타';
  static String _catEmoji(String backend) => _catEmojis[backend] ?? '📋';

  static (Color, Color, IconData) _categoryStyle(String backend) {
    switch (backend) {
      case 'PENSION': return (AppColors.primary, AppColors.primary3, Icons.home_work_rounded);
      case 'CHARTER_BUS': return (AppColors.blue, AppColors.blue3, Icons.directions_bus_rounded);
      case 'WORKSHOP': return (AppColors.orange, AppColors.orangeBg, Icons.speaker_rounded);
      case 'RESTAURANT': return (AppColors.yellow, AppColors.yellowBg, Icons.outdoor_grill_rounded);
      default: return (AppColors.green, AppColors.green3, Icons.category_rounded);
    }
  }

  // ── 인증 ──────────────────────────────────────
  static Future<bool> login(String email, String password) async {
    try {
      final data = await _request('POST', '/users/login', body: {'email': email, 'password': password}) as Map<String, dynamic>;
      UserSession.instance.setUser(
        name: data['name'] as String,
        email: data['email'] as String,
        token: data['token'] as String,
        userId: data['userId'] as int,
      );
      _sessionExpiredHandled = false; // ✅ 새로 로그인 성공 시 다음 만료 감지를 위해 초기화
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> signUp(String name, String email, String password) async {
    try {
      await _request('POST', '/users/signup', body: {'name': name, 'email': email, 'password': password});
      // 회원가입 API는 토큰을 내려주지 않으므로 가입 직후 로그인해서 토큰 발급
      return await login(email, password);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> socialLogin(String provider) async {
    if (!kIsWeb) {
      throw ApiException('소셜 로그인은 아직 웹에서만 지원돼요');
    }
    final data = await openOAuthPopup('$_base/oauth/$provider/authorize');
    if (data == null) return false; // 사용자가 팝업을 그냥 닫음
    UserSession.instance.setUser(
      name: data['name'] as String,
      email: data['email'] as String,
      token: data['token'] as String,
      userId: data['userId'] as int,
    );
    _sessionExpiredHandled = false; // ✅ 새로 로그인 성공 시 다음 만료 감지를 위해 초기화
    return true;
  }

  // ── 알림 ──────────────────────────────────────
  static String _notifTypeFor(String backendType) {
    switch (backendType) {
      case 'QUOTE_RECEIVED':
      case 'QUOTE_ACCEPTED':
      case 'QUOTE_REJECTED':
      case 'RESERVATION_CONFIRMED':
      case 'RESERVATION_CANCELLED':
        return 'quote';
      case 'MESSAGE_RECEIVED':
        return 'chat';
      default:
        return 'system';
    }
  }

  static String _notifTitleFor(String backendType) {
    switch (backendType) {
      case 'QUOTE_RECEIVED': return '새 견적이 도착했어요!';
      case 'QUOTE_ACCEPTED': return '견적이 수락됐어요!';
      case 'QUOTE_REJECTED': return '견적이 거절됐어요';
      case 'MESSAGE_RECEIVED': return '새 메시지가 도착했어요';
      case 'RESERVATION_CONFIRMED': return '예약이 확정됐어요!';
      case 'RESERVATION_CANCELLED': return '예약이 취소됐어요';
      default: return '알림';
    }
  }

  static Future<List<NotifItem>> fetchNotifications() async {
    final list = await _request('GET', '/notifications') as List<dynamic>;
    return list.map((n) {
      final m = n as Map<String, dynamic>;
      final type = m['type'] as String;
      return NotifItem(
        id: '${m['notificationId']}',
        type: _notifTypeFor(type),
        title: _notifTitleFor(type),
        body: m['message'] as String,
        time: _relativeTime(m['createdAt'] as String),
        isRead: m['isRead'] as bool,
      );
    }).toList();
  }

  static Future<void> markNotifRead(String id) async {
    final notifId = int.tryParse(id);
    if (notifId == null) return; // 로컬에서만 생성된 알림(견적 등록 등)은 서버 반영 대상 아님
    try {
      await _request('PATCH', '/notifications/$notifId/read');
    } catch (_) {
      // 읽음 처리 실패는 조용히 무시 — UI는 이미 낙관적으로 읽음 표시됨
    }
  }

  // ── 게시글 + 입찰(견적) ─────────────────────────
  static Future<List<PostData>> fetchPosts() async {
    // 실패하면 예외를 던진다 — 빈 목록으로 바꿔 돌려주면 "글이 없는 것"처럼 보여서 장애를 알아챌 수 없음 (화면이 _errorMsg 로 알린다)
    final list = await _request('GET', '/posts') as List<dynamic>;
    return await Future.wait(list.map((p) => _toPostData(p as Map<String, dynamic>)));
  }

  static Future<PostData> _toPostData(Map<String, dynamic> m) async {
    final postId = m['postId'];
    final category = m['category'] as String? ?? 'ETC';
    List<dynamic> quotes = [];
    try {
      quotes = await _request('GET', '/quotes?postId=$postId') as List<dynamic>;
    } catch (_) {
      // 견적 조회 실패해도 게시글 자체는 표시
    }
    const bidColors = [AppColors.primary, AppColors.green, AppColors.orange, AppColors.blue];
    final bids = <BidItem>[];
    for (var i = 0; i < quotes.length; i++) {
      final qm = quotes[i] as Map<String, dynamic>;
      bids.add(BidItem(
        id: '${qm['quoteId']}',
        hostName: qm['hostName'] as String,
        badge: '호스트',
        price: '₩${_formatWon(qm['price'] as int)}',
        message: qm['description'] as String? ?? '',
        time: _relativeTime(qm['createdAt'] as String),
        color: bidColors[i % bidColors.length],
      ));
    }
    final startDate = m['startDate'] as String?;
    final endDate = m['endDate'] as String?;
    final headcount = m['headcount'] as int?;
    final budget = m['budget'] as int?;
    return PostData(
      id: '$postId',
      title: m['title'] as String,
      cat: _catLabel(category),
      catEmoji: _catEmoji(category),
      loc: m['region'] as String? ?? '',
      count: headcount != null ? '$headcount명' : '-',
      budget: (budget != null && budget > 0) ? '${(budget / 10000).round()}만원' : '제한 없음',
      bidCount: bids.length,
      authorName: m['userName'] as String,
      authorBadge: '일반',
      detail: m['content'] as String? ?? '',
      deadline: startDate != null ? _formatIsoDate(startDate) : _formatDate(m['createdAt'] as String),
      schedule: (startDate != null && endDate != null) ? '${_formatIsoDate(startDate)} — ${_formatIsoDate(endDate)}' : null,
      tags: const [],
      bids: bids,
      status: m['status'] as String? ?? 'RECRUITING',
      userId: m['userId'] as int?,
    );
  }

  /// 게시글 등록 — 실패하면 예외를 그대로 던진다 (호출부가 사용자에게 알려야 함. 조용히 삼키면 서버에는 없는데 내 화면에만 보이는 글이 생김)
  static Future<PostData> createPost(Map<String, String> data) async {
    final startDate = data['startDateIso'];
    final endDate = data['endDateIso'];
    final created = await _request('POST', '/posts', body: {
        'title': data['title'],
        'content': data['detail'] ?? '',
        'region': data['region'],
        if (startDate != null) 'startDate': startDate,
        if (endDate != null) 'endDate': endDate,
        'headcount': int.tryParse(data['headcount'] ?? '') ?? 1,
        'budget': int.tryParse(data['budget'] ?? '') ?? 0,
        'category': _backendCategory(data['cat']),
    }) as Map<String, dynamic>;
    return await _toPostData(created);
  }

  /// 게시글 작성자가 특정 견적을 수락 — 백엔드가 자동으로 채팅방 생성 + 게시글 마감
  static Future<void> acceptQuote(String quoteId) async {
    await _request('PATCH', '/quotes/$quoteId/accept');
  }

  static Future<void> rejectQuote(String quoteId) async {
    await _request('PATCH', '/quotes/$quoteId/reject');
  }

  /// 호스트가 게시글에 견적(가격+설명) 제출 — 제출과 동시에 백엔드가 채팅방 자동 생성
  static Future<bool> createQuote({required String postId, required int price, required String description}) async {
    try {
      await _request('POST', '/quotes?postId=$postId', body: {'price': price, 'description': description});
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 내가(호스트로서) 제출한 견적 목록
  static Future<List<Map<String, dynamic>>> fetchMyQuotes() async {
    final list = await _request('GET', '/quotes/me') as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  // ── 게시글 임시저장 ─────────────────────────────
  static Future<Map<String, dynamic>?> fetchDraft() async {
    try {
      return await _request('GET', '/post-drafts/me') as Map<String, dynamic>?;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> saveDraft(Map<String, dynamic> data) async {
    try {
      await _request('PUT', '/post-drafts/me', body: data);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> deleteDraft() async {
    try {
      await _request('DELETE', '/post-drafts/me');
    } catch (_) {}
  }

  // ── 사용자 ────────────────────────────────────
  static Future<Map<String, String>> fetchMe() async {
    final data = await _request('GET', '/users/me') as Map<String, dynamic>;
    return {'name': data['name'] as String, 'email': data['email'] as String};
  }

  /// 백엔드는 name/phone만 지원 (email/birth는 개념 자체가 없음 — 로컬 표시용으로만 유지)
  static Future<bool> updateProfile({required String name, String? phone}) async {
    try {
      await _request('PATCH', '/users/me', body: {'name': name, 'phone': phone});
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 내가 등록한 게시글(견적 요청) 목록
  static Future<List<PostData>> fetchMyPosts() async {
    try {
      final list = await _request('GET', '/posts/me') as List<dynamic>;
      return await Future.wait(list.map((p) => _toPostData(p as Map<String, dynamic>)));
    } catch (_) {
      return [];
    }
  }

  // ── 서비스/탐색 ────────────────────────────────
  static Future<List<ServiceItem>> fetchServices() async {
    try {
      final list = await _request('GET', '/services') as List<dynamic>;
      return await Future.wait(list.map((s) => _toServiceItem(s as Map<String, dynamic>)));
    } catch (_) {
      return [];
    }
  }

  static Future<ServiceItem> _toServiceItem(Map<String, dynamic> m) async {
    final hostId = m['hostId'] as int;
    final category = m['category'] as String? ?? 'ETC';
    final style = _categoryStyle(category);

    final options = (m['options'] as List<dynamic>? ?? []).map((o) {
      final om = o as Map<String, dynamic>;
      return ServiceOptionData(
        id: '${om['optionId']}',
        name: om['name'] as String,
        description: om['description'] as String?,
        price: om['price'] as int,
        capacity: om['capacity'] as int? ?? 1,
        imageUrl: om['imageUrl'] as String?,
      );
    }).toList();
    final prices = options.map((o) => o.price).toList();
    final priceLabel = prices.isEmpty
        ? '가격 문의'
        : '₩${_formatWon(prices.reduce((a, b) => a < b ? a : b))}${prices.length > 1 ? '~' : ''}';

    List<ReviewItem> reviews = [];
    try {
      final reviewList = await _request('GET', '/reviews/host/$hostId') as List<dynamic>;
      reviews = reviewList.map((r) {
        final rm = r as Map<String, dynamic>;
        return ReviewItem(
          id: '${rm['reviewId']}',
          name: rm['guestName'] as String,
          date: _formatDate(rm['createdAt'] as String),
          rating: (rm['rating'] as num).toDouble(),
          comment: rm['content'] as String? ?? '',
        );
      }).toList();
    } catch (_) {
      // 리뷰 조회 실패해도 서비스 자체는 표시
    }

    final avgRating = m['averageRating'] as num?;

    return ServiceItem(
      id: '${m['serviceId']}',
      title: m['title'] as String,
      location: m['region'] as String? ?? '',
      price: priceLabel,
      score: avgRating != null ? avgRating.toStringAsFixed(1) : '0.0',
      reviewCount: '${reviews.length}',
      tag: '',
      tagColor: style.$1,
      cardColor: style.$2,
      icon: style.$3,
      category: _catLabel(category),
      chips: options.take(3).map((o) => o.name).toList(),
      hostName: m['hostName'] as String,
      hostBadge: '호스트',
      description: m['description'] as String? ?? '',
      highlights: options.map((o) => '${o.name} · ₩${_formatWon(o.price)}').toList(),
      reviews: reviews,
      options: options,
      hostId: hostId,
      imageUrl: m['imageUrl'] as String?,
    );
  }

  /// 내가(호스트로서) 등록한 서비스 목록 — 실패 시 예외를 던져 호출부가 "없음"과 "로딩 실패"를 구분할 수 있게 함
  static Future<List<ServiceItem>> fetchMyServices() async {
    final list = await _request('GET', '/services/me') as List<dynamic>;
    return await Future.wait(list.map((s) => _toServiceItem(s as Map<String, dynamic>)));
  }

  /// 서비스 등록 — categoryLabel: '숙소'/'버스'/'장비'/'기타' — 성공 시 새 serviceId 반환
  static Future<String?> createService({
    required String title,
    required String description,
    required String region,
    required String categoryLabel,
  }) async {
    try {
      final data = await _request('POST', '/services', body: {
        'title': title,
        'description': description,
        'region': region,
        'category': _backendCategory(categoryLabel),
      }) as Map<String, dynamic>;
      return data['serviceId'].toString();
    } catch (_) {
      return null;
    }
  }

  static Future<bool> updateService({
    required String serviceId,
    required String title,
    required String description,
    required String region,
    required String categoryLabel,
  }) async {
    try {
      await _request('PATCH', '/services/$serviceId', body: {
        'title': title,
        'description': description,
        'region': region,
        'category': _backendCategory(categoryLabel),
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> deleteService(String serviceId) async {
    try {
      await _request('DELETE', '/services/$serviceId');
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 옵션 추가 — 성공 시 새 optionId 반환
  static Future<String?> addServiceOption({
    required String serviceId,
    required String name,
    required String description,
    required int price,
    required int capacity,
  }) async {
    try {
      final data = await _request('POST', '/services/$serviceId/options', body: {
        'name': name,
        'description': description,
        'price': price,
        'capacity': capacity,
      }) as Map<String, dynamic>;
      return data['optionId'].toString();
    } catch (_) {
      return null;
    }
  }

  static Future<bool> deleteServiceOption({required String serviceId, required String optionId}) async {
    try {
      await _request('DELETE', '/services/$serviceId/options/$optionId');
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 멀티파트 이미지 업로드 공통 헬퍼 — 실패 시 예외를 던져 호출부가 메시지를 보여줄 수 있게 함
  static Future<void> _uploadImage(String path, XFile file) async {
    final uri = Uri.parse('$_base$path');
    final request = http.MultipartRequest('POST', uri);
    final token = UserSession.instance.token;
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    final bytes = await file.readAsBytes();
    request.files.add(http.MultipartFile.fromBytes('file', bytes, filename: file.name));

    final streamed = await request.send();
    final res = await http.Response.fromStream(streamed);
    final decoded = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    if (decoded['success'] != true) {
      throw ApiException(decoded['message'] as String? ?? '이미지 업로드에 실패했어요');
    }
  }

  static Future<bool> uploadServiceImage(String serviceId, XFile file) async {
    try {
      await _uploadImage('/services/$serviceId/image', file);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> uploadServiceOptionImage({required String serviceId, required String optionId, required XFile file}) async {
    try {
      await _uploadImage('/services/$serviceId/options/$optionId/image', file);
      return true;
    } catch (_) {
      return false;
    }
  }

  // ── 찜 ────────────────────────────────────────
  static Future<void> addWish(String serviceId) async {
    try {
      await _request('POST', '/wishes/$serviceId');
    } catch (_) {
      // 실패해도 UI는 이미 낙관적으로 반영됨
    }
  }

  static Future<void> removeWish(String serviceId) async {
    try {
      await _request('DELETE', '/wishes/$serviceId');
    } catch (_) {}
  }

  static Future<void> addPostWish(String postId) async {
    try {
      await _request('POST', '/wishes/posts/$postId');
    } catch (_) {}
  }

  static Future<void> removePostWish(String postId) async {
    try {
      await _request('DELETE', '/wishes/posts/$postId');
    } catch (_) {}
  }

  /// 로그인 직후 찜 상태 복원용 — wishedServiceIds에 채워 넣는다
  static Future<Set<String>> fetchMyWishServiceIds() async {
    try {
      final list = await _request('GET', '/wishes/me') as List<dynamic>;
      return list
          .map((w) => w as Map<String, dynamic>)
          .where((w) => w['serviceId'] != null)
          .map((w) => '${w['serviceId']}')
          .toSet();
    } catch (_) {
      return {};
    }
  }

  /// 로그인 직후 찜 상태 복원용 — wishedPostIds에 채워 넣는다
  static Future<Set<String>> fetchMyWishPostIds() async {
    try {
      final list = await _request('GET', '/wishes/me') as List<dynamic>;
      return list
          .map((w) => w as Map<String, dynamic>)
          .where((w) => w['postId'] != null)
          .map((w) => '${w['postId']}')
          .toSet();
    } catch (_) {
      return {};
    }
  }

  // ── 채팅 ──────────────────────────────────────
  /// 🔄 실제 채팅방은 견적 수락 시 자동 생성되는 구조라 여기서는 생성하지 않음.
  /// 이미 존재하는 채팅방 목록만 조회한다.
  static Future<List<ChatRoom>> fetchChatRooms() async {
    try {
      final list = await _request('GET', '/chatrooms') as List<dynamic>;
      return await Future.wait(list.map((c) => _toChatRoom(c as Map<String, dynamic>)));
    } catch (_) {
      return [];
    }
  }

  static Future<ChatRoom> _toChatRoom(Map<String, dynamic> m) async {
    final myId = UserSession.instance.userId;
    final isHost = myId != null && myId == (m['hostId'] as int);
    final otherName = isHost ? m['guestName'] as String : m['hostName'] as String;
    final postId = m['postId'];

    Map<String, dynamic>? post;
    try {
      post = await _request('GET', '/posts/$postId') as Map<String, dynamic>;
    } catch (_) {}
    final category = post?['category'] as String? ?? 'ETC';

    Map<String, dynamic>? matchedQuote;
    try {
      final quotes = await _request('GET', '/quotes?postId=$postId') as List<dynamic>;
      for (final q in quotes) {
        final qm = q as Map<String, dynamic>;
        if ('${qm['quoteId']}' == '${m['quoteId']}') {
          matchedQuote = qm;
          break;
        }
      }
    } catch (_) {}

    final style = _categoryStyle(category);
    List<dynamic> messages = [];
    try {
      messages = await _request('GET', '/chatrooms/${m['chatroomId']}/messages') as List<dynamic>;
    } catch (_) {}
    final last = messages.isNotEmpty ? messages.last as Map<String, dynamic> : null;

    final startDate = post?['startDate'] as String?;
    final endDate = post?['endDate'] as String?;
    final headcount = post?['headcount'] as int?;

    return ChatRoom(
      id: '${m['chatroomId']}',
      hostName: otherName,
      hostType: '${_catEmoji(category)} ${_catLabel(category)}',
      lastMessage: last != null ? last['content'] as String : '채팅방이 생성됐어요',
      time: last != null ? _relativeTime(last['createdAt'] as String) : _relativeTime(m['createdAt'] as String),
      color: style.$1,
      icon: style.$3,
      isOnline: false,
      isGuest: !isHost,
      quotePrice: matchedQuote != null ? '₩${_formatWon(matchedQuote['price'] as int)}' : null,
      quotePeriod: (startDate != null && endDate != null) ? '${_formatIsoDate(startDate)} — ${_formatIsoDate(endDate)}' : null,
      quotePeople: headcount != null ? '$headcount명' : null,
      quoteDeadline: null, // 백엔드에 견적 유효기간 개념 없음
      quoteId: matchedQuote != null ? '${matchedQuote['quoteId']}' : null,
      quoteStatus: matchedQuote != null ? matchedQuote['status'] as String? : null,
    );
  }

  static Future<List<Map<String, dynamic>>> fetchMessages(String chatroomId) async {
    final list = await _request('GET', '/chatrooms/$chatroomId/messages') as List<dynamic>;
    final myId = UserSession.instance.userId;
    return list.map((m) {
      final mm = m as Map<String, dynamic>;
      return <String, dynamic>{
        'isMe': myId != null && myId == (mm['senderId'] as int),
        'text': mm['content'] as String,
        'time': _formatTimeOfDay(mm['createdAt'] as String),
      };
    }).toList();
  }

  static Future<void> sendMessage(String roomId, String text) async {
    await _request('POST', '/chatrooms/$roomId/messages', body: {'content': text});
  }

  // ── 예약 ──────────────────────────────────────
  /// 예약 생성 — 성공 시 새 reservationId 반환 (결제 단계로 이어감), 실패 시 null
  static Future<String?> createReservation({
    required String optionId,
    required DateTime startDate,
    required DateTime endDate,
    required int headcount,
  }) async {
    try {
      final data = await _request('POST', '/reservations', body: {
        'optionId': int.parse(optionId),
        'startDate': _isoDate(startDate),
        'endDate': _isoDate(endDate),
        'headcount': headcount,
      }) as Map<String, dynamic>;
      return '${data['reservationId']}';
    } catch (_) {
      return null;
    }
  }

  /// 간이 결제 처리 — 🔄 실제 PG 연동 시 이 메서드 내부만 실제 결제 SDK 호출로 교체
  static Future<bool> payReservation(String reservationId) async {
    try {
      await _request('PATCH', '/reservations/$reservationId/pay');
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<List<Map<String, dynamic>>> fetchMyReservations() async {
    final list = await _request('GET', '/reservations/me') as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  static Future<void> cancelReservation(String reservationId, {String? reason}) async {
    await _request('PATCH', '/reservations/$reservationId/cancel', body: {
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
  }

  /// 내(호스트)가 받은 예약 요청 목록
  static Future<List<Map<String, dynamic>>> fetchHostReservations() async {
    try {
      final list = await _request('GET', '/reservations/host/me') as List<dynamic>;
      return list.cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }

  static Future<bool> confirmReservation(String reservationId) async {
    try {
      await _request('PATCH', '/reservations/$reservationId/confirm');
      return true;
    } catch (_) {
      return false;
    }
  }

  // ── 리뷰 ──────────────────────────────────────
  /// 호스트는 예약에서 서버가 파생하므로 클라이언트가 별도로 지정하지 않음
  static Future<bool> createReview({
    required int reservationId,
    required int rating,
    required String content,
  }) async {
    try {
      await _request('POST', '/reviews', body: {
        'reservationId': reservationId,
        'rating': rating,
        'content': content,
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<List<Map<String, dynamic>>> fetchMyReviews() async {
    final list = await _request('GET', '/reviews/me') as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  // ── 계정 설정 ──────────────────────────────────
  static Future<void> changePassword({required String currentPassword, required String newPassword}) async {
    await _request('PATCH', '/users/me/password', body: {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    });
  }

  static Future<bool> fetchNotificationsEnabled() async {
    final data = await _request('GET', '/users/me') as Map<String, dynamic>;
    return data['notificationsEnabled'] as bool? ?? true;
  }

  static Future<void> updateNotificationsEnabled(bool enabled) async {
    await _request('PATCH', '/users/me/notification-setting', body: {'enabled': enabled});
  }

}
