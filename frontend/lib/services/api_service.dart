import 'package:clock/clock.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/payment.dart';
import '../models/reverse_data.dart' show PriceStats, statsFromServices, catMeta, postsRevision, myRejectedQuotePosts, myRejectedHostIds, payTarget, openChatRoomId;
import 'demo_catalog.dart';
import '../models/user_session.dart';
import 'oauth/oauth_popup.dart';
import '../widgets/nudge_hosts_sheet.dart' show nudgedServices;

// ════════════════════════════════════════════════
// API Service Layer — 백엔드 연동 포인트
// 실제 연동됨: 인증(+소셜 로그인), 알림, 게시글+견적(입찰), 견적 수락, 서비스 탐색,
//            찜, 채팅방+메시지, 예약, 리뷰, 비밀번호 변경, 알림 설정, 사진 업로드
// ════════════════════════════════════════════════

// 토큰 갱신 결과 — rejected: 서버가 리프레시 토큰을 거부(다시 로그인 필요), failed: 네트워크/서버 문제(로그인은 유지)
enum _RefreshResult { ok, rejected, failed }

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}

class ApiService {
  // ✅ 배포 시 --dart-define=API_BASE_URL=https://<백엔드 도메인>/api 로 오버라이드
  static const _base = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://localhost:8080/api');

  /// 백엔드 없이 화면만 개발할 때 쓰는 Mock 모드 — 기본은 꺼짐(실제 백엔드 호출).
  /// 화면 개발 시에만 --dart-define=MOCK_MODE=true 로 켠다 (MOCK_MODE_GUIDE.md).
  /// 컴파일 상수라서 기본 빌드에서는 데모 로그인 버튼 등 Mock 전용 코드가 빠진다.
  static const bool isMockMode = bool.fromEnvironment('MOCK_MODE', defaultValue: false);

  /// 서버 주소 없이 빌드한 실서버용 앱 — 휴대폰에서는 localhost에 닿지 않아 아무것도 동작하지 않는다.
  /// 빌드: flutter build apk --dart-define-from-file=config/prod.json
  static bool get isMissingServerUrl => !isMockMode && kReleaseMode && _base.contains('localhost');

  static final Map<String, String> _mockUsers = {
    'demo@spacehub.local': 'hubdemo1234',
  };
  static final Map<String, String> _mockNames = {
    'demo@spacehub.local': '데모 사용자',
  };
  // 찜은 계정마다 따로 — 데모 계정만 시연용으로 다른 사장님 서비스(대청호 호수뷰, demo-svc-1)를 찜해 둔 상태에서 시작한다
  // (전에는 데모 계정 본인의 svc-1이라 자기 서비스를 찜한 모양이었다)
  static final Map<String, Set<String>> _mockWishesByEmail = {};
  static Set<String> get _mockWishedServices => _mockWishesByEmail.putIfAbsent(UserSession.instance.email, () => _isMockDemo ? {'demo-svc-1'} : <String>{});
  static final Set<String> _mockWishedPosts = <String>{};
  static Map<String, dynamic>? _mockPostDraft;

  static const _mockDemoEmail = 'demo@spacehub.local';

  /// 지금 Mock 데모 계정으로 로그인했는지 — 데모 전용 데이터(내 서비스, 받은 예약, 제안 받은 채팅방)는 데모 계정에만 보인다
  static bool get _isMockDemo => UserSession.instance.email == _mockDemoEmail;

  /// Mock 사용자 번호 — 데모 계정은 1(데모 요청의 작성자), 새로 가입한 계정은 저마다 다른 번호.
  /// 전에는 모두 1이라 새로 가입한 손님이 데모 계정의 요청을 자기 글로 봤다
  static int _mockUserId(String email) => email == _mockDemoEmail ? 1 : 1000 + (email.hashCode & 0xFFFFF);

  /// Mock에서 내가 사장님으로 가진 서비스 — 주인(hostId)으로 고른다. 데모 계정은 svc-1·svc-2를 가진 채 시작하고,
  /// 새 계정은 직접 등록한 서비스만 (전에는 '목록의 처음 두 개'라 새로 등록하면 기존 서비스가 밀려났다)
  static Iterable<ServiceItem> get _mockMyServices {
    final me = UserSession.instance.userId;
    return me == null ? const <ServiceItem>[] : _mockServices.where((s) => s.hostId == me);
  }

  /// Mock 데모 계정 본인의 서비스 ID — AI 픽 등에서 나에게 알림을 보내지 않게
  static Set<String> get mockMyServiceIds => _mockMyServices.map((s) => s.id).toSet();

  static final List<ServiceItem> _mockServices = [
    ServiceItem(
      id: 'svc-1', hostId: 1, title: '청주 숲속 독채 펜션', location: '충북 청주',
      imageUrl: 'asset:assets/demo_photos/16.jpg', images: const [ImageItem(id: 'demo-img-own-1', url: 'asset:assets/demo_photos/16.jpg')],
      price: '₩150,000~', score: '4.7', reviewCount: '3',
      tag: '인기', tagColor: catMeta('펜션').color, cardColor: catMeta('펜션').tint,
      icon: Icons.cabin_rounded, category: '펜션', chips: const ['독채', '바비큐', '단체'],
      hostName: '숲속스테이', hostBadge: '사장님',
      description: '단체 모임에 적합한 넓은 독채 숙소입니다.',
      highlights: const ['최대 20명', '바비큐 시설', '주차 가능'],
      reviews: const [
        ReviewItem(id: '3', name: '김서연', date: '2026.10.24', rating: 5, comment: '동아리 MT로 다녀왔는데 넓고 깨끗했어요. 바비큐장도 바로 앞이라 편했습니다.'),
        ReviewItem(id: '2', name: '이도윤', date: '2026.10.11', rating: 4, comment: '주차 공간이 넉넉해서 좋았어요. 저녁에는 조금 추웠습니다.'),
        ReviewItem(id: '1', name: '박지호', date: '2026.09.27', rating: 5, comment: '사장님이 친절하시고 인원 추가도 잘 맞춰 주셨어요.'),
      ],
      options: const [
        ServiceOptionData(
          id: 'opt-1', name: '독채 전체 (복층)', description: '거실과 침실 3개, 바비큐 테라스를 함께 쓰는 독채입니다.',
          price: 250000, capacity: 20, baseCapacity: 12, amenities: ['바비큐', '주차', '와이파이', '취사 가능', '노래방'],
        ),
        ServiceOptionData(
          id: 'opt-1b', name: '별채 (소규모)', description: '10명 이하 소규모 모임에 맞는 별채입니다.',
          price: 150000, capacity: 10, baseCapacity: 6, amenities: ['주차', '와이파이', '취사 가능'],
        ),
      ],
    ),
    ServiceItem(
      id: 'svc-2', hostId: 1, title: '충청권 단체 전세버스', location: '충북 청주',
      imageUrl: 'asset:assets/demo_photos/17.jpg', images: const [ImageItem(id: 'demo-img-own-2', url: 'asset:assets/demo_photos/17.jpg')],
      price: '₩350,000~', score: '0.0', reviewCount: '0',
      tag: '단체 추천', tagColor: AppColors.blue, cardColor: AppColors.blue3,
      icon: Icons.directions_bus_rounded, category: '전세버스', chips: const ['45인승', '왕복', '기사 포함'],
      hostName: '청주관광버스', hostBadge: '사장님',
      description: '단체 모임과 워크숍 이동을 위한 전세버스입니다.',
      highlights: const ['45인승', '보험 가입', '일정 협의 가능'],
      reviews: const [], options: const [
        ServiceOptionData(id: 'opt-2', name: '45인승 왕복', price: 350000, capacity: 45),
      ],
    ),
    ..._demoServiceItems(),
  ];

  static final List<PostData> _mockPosts = [
    PostData(
      id: 'post-1', title: '단체 숙소 및 바비큐 제안 요청',
      cat: '펜션', catEmoji: '🏡', loc: '충북 보은', count: '35명',
      budget: '150만원', bidCount: 2, authorName: '김민준', authorBadge: '손님',
      detail: '1박 2일 단체 모임입니다. 단체 숙소와 바비큐 이용이 가능한 곳을 찾습니다.',
      deadline: _demoDay(5), schedule: '${_demoDay(5)} — ${_demoDay(6)}',
      tags: const ['단체', '바비큐', '숙박'], status: 'RECRUITING',
      bids: [
        BidItem(id: 'bid-1', hostName: '의림지황토', badge: '사장님', price: '₩1,200,000', message: '단체 숙박과 바비큐 포함 견적입니다.', time: '20분 전', color: AppColors.primary),
        BidItem(id: 'bid-2', hostName: '속리산힐링', badge: '사장님', price: '₩1,350,000', message: '독채 전체 이용 기준입니다.', time: '1시간 전', color: AppColors.green),
      ],
    ),
    PostData(
      id: 'post-2', title: '워크숍 전세버스 제안 받아요',
      cat: '전세버스', catEmoji: '🚌', loc: '충북 청주', count: '42명',
      budget: '50만원', bidCount: 1, authorName: '이서연', authorBadge: '손님',
      detail: '청주에서 출발해 제천으로 왕복 이동할 전세버스를 찾고 있습니다.',
      deadline: _demoDay(10), schedule: _demoDay(10),
      tags: const ['워크숍', '왕복', '전세버스'], status: 'RECRUITING',
      bids: [
        BidItem(id: 'bid-3', hostName: '세종관광', badge: '사장님', price: '₩420,000', message: '45인승 왕복 운행 가능합니다.', time: '방금', color: AppColors.blue),
      ],
    ),
    PostData(
      id: 'post-3', title: '동아리 행사 음식 케이터링 요청',
      cat: '식당', catEmoji: '🍽️', loc: '충북 청주', count: '60명',
      budget: '100만원', bidCount: 0, authorName: '박지훈', authorBadge: '손님',
      detail: '저녁 행사에 제공할 단체 식사와 간식 견적을 받고 싶습니다.',
      deadline: _demoDay(18), schedule: _demoDay(18),
      tags: const ['동아리', '단체 식사'], status: 'RECRUITING', bids: const [],
    ),
    PostData(
      id: 'post-4', title: '신입생 워크숍 레크리에이션 진행자',
      cat: '워크숍', catEmoji: '🧩', loc: '충북 괴산', count: '55명',
      budget: '30만원', bidCount: 0, authorName: '최유진', authorBadge: '손님',
      detail: '실내에서 진행할 수 있는 팀 빌딩 게임과 레크리에이션을 찾습니다.',
      deadline: _demoDay(23), schedule: _demoDay(23),
      tags: const ['워크숍', '팀 빌딩'], status: 'RECRUITING', bids: const [],
    ),
    ..._demoPostItems(),
  ];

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
    resetAccountData();
    onSessionExpired?.call();
  }

  // ── 토큰 갱신 ─────────────────────────────────
  // 액세스 토큰은 짧게(기본 30분) 쓰고, 만료되면 리프레시 토큰으로 새로 받는다. 로그인/가입/갱신 요청 자체는 이 처리를 건너뛴다
  static bool _isAuthExempt(String path) =>
      path.startsWith('/users/login') || path.startsWith('/users/signup') || path.startsWith('/auth/');

  /// 로그인/가입이 실패한 이유(서버 메시지) — 잠금(너무 많은 시도) 같은 안내를 화면에 보여줄 때 쓴다
  static String? lastAuthError;
  static const signUpDoneLoginFailed = '가입은 끝났어요. 로그인 화면에서 같은 이메일로 로그인해주세요';

  // 같은 순간에 여러 요청이 만료돼도 갱신은 한 번만 하고 결과를 함께 쓴다 (리프레시 토큰은 한 번 쓰면 교체되기 때문)
  static Future<_RefreshResult>? _refreshing;

  static Future<_RefreshResult> _refreshSession() {
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  static Future<_RefreshResult> _doRefresh() async {
    final refreshToken = UserSession.instance.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) return _RefreshResult.rejected;
    try {
      final res = await http.post(
        Uri.parse('$_base/auth/refresh'),
        headers: {'Content-Type': 'application/json; charset=utf-8'},
        body: jsonEncode({'refreshToken': refreshToken}),
      // 다른 요청처럼 15초 — 서버가 갱신에 답하지 않으면 이 갱신을 기다리는 모든 요청이 끝없이 돌았다 (통합테스트 I-37)
      ).timeout(const Duration(seconds: 15));
      final decoded = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      if (decoded['success'] == true) {
        _applyTokens(decoded['data'] as Map<String, dynamic>);
        return _RefreshResult.ok;
      }
      return (res.statusCode == 401 || res.statusCode == 400) ? _RefreshResult.rejected : _RefreshResult.failed;
    } catch (_) {
      return _RefreshResult.failed;
    }
  }

  static void _applyTokens(Map<String, dynamic> data) {
    UserSession.instance.setTokens(
      token: data['token'] as String,
      refreshToken: data['refreshToken'] as String?,
      expiresInSeconds: (data['expiresIn'] as num?)?.toInt(),
    );
    UserSession.instance.persist(); // 새로고침해도 새 토큰을 쓰도록 저장 (실패해도 무시)
  }

  // 만료 1분 전이면 요청 전에 미리 갱신한다 — 요청이 401 로 한 번 실패했다가 다시 가는 일을 줄인다
  static Future<void> _ensureFreshToken() async {
    final s = UserSession.instance;
    if (s.token == null || s.refreshToken == null || s.accessExpiresAt == null) return;
    if (clock.now().isBefore(s.accessExpiresAt!.subtract(const Duration(seconds: 60)))) return;

    final result = await _refreshSession();
    if (result == _RefreshResult.rejected) {
      _handleSessionExpired();
      throw ApiException('세션이 만료됐어요. 다시 로그인해주세요.');
    }
    // failed(네트워크 문제)면 일단 요청을 보내 보고, 서버가 401 을 주면 그때 다시 처리한다
  }

  /// 소켓처럼 요청 밖에서 토큰을 쓰기 전에 호출 — 만료됐거나 곧 만료되면 새로 받아 둔다
  static Future<void> ensureFreshToken() async {
    if (isMockMode) return;
    try {
      await _ensureFreshToken();
    } catch (_) {}
  }

  /// 로그아웃 — 서버에서 리프레시 토큰을 폐기하고(쓰던 액세스 토큰도 바로 막힘) 로컬 세션을 지운다.
  /// 서버 호출이 실패해도 로컬 로그아웃은 반드시 끝낸다.
  static Future<void> logout() async {
    final token = UserSession.instance.token;
    final refreshToken = UserSession.instance.refreshToken;
    if (!isMockMode && (token != null || refreshToken != null)) {
      try {
        await http.post(
          Uri.parse('$_base/auth/logout'),
          headers: {
            'Content-Type': 'application/json; charset=utf-8',
            if (token != null) 'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'refreshToken': refreshToken}),
        ).timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    UserSession.instance.clear();
    resetAccountData();
  }

  /// 앞 계정이 본 화면 데이터를 모두 비운다 — 로그아웃·세션 만료 때.
  /// 전에는 세션만 지워, 전시 노트북에서 다음 관람객이 로그인하면 불러오는 동안(불러오기가 실패하면 계속)
  /// 앞 사람의 알림·채팅방·요청·종 배지 숫자가 보였다
  static void resetAccountData() {
    myRejectedQuotePosts.clear(); // 다음 계정에 앞 계정의 거절 기록이 남지 않게
    myRejectedHostIds.clear();
    kPosts.clear();
    kServices.clear();
    kServicesLoaded = false;
    kNotifs.clear();
    kChatRooms.clear();
    kMyQuotes.clear();
    mutedNotiTypes.clear();
    nudgedServices.value = const {};
    payTarget.value = null;
    openChatRoomId.value = null;
  }

  static const _kNetworkError = '서버에 연결하지 못했어요. 네트워크를 확인하고 다시 시도해주세요';

  /// 서버가 꺼져 있어도 화면이 멈추지 않게 요청마다 시간을 제한한다.
  /// AI 매칭과 결제 승인은 외부 서비스를 거쳐 더 오래 걸린다
  static Duration _timeoutFor(String path) =>
      path.startsWith('/ai-pick') || path.startsWith('/payments') ? const Duration(seconds: 45) : const Duration(seconds: 15);

  /// 진행 중인 조회 — 여러 화면이 동시에 같은 목록을 부르면 서버에는 한 번만 보낸다
  static final Map<String, Future<dynamic>> _inFlight = {};

  static Future<dynamic> _request(String method, String path, {Map<String, dynamic>? body, bool retried = false}) {
    if (method != 'GET') return _send(method, path, body: body, retried: retried);
    final key = '${UserSession.instance.token}|$path'; // 계정이 바뀌면 공유하지 않는다
    // 콜백은 값을 돌려주면 안 된다 — remove가 돌려준 이 Future를 기다리게 되어 끝나지 않는다
    return _inFlight[key] ??= _send(method, path, retried: retried).whenComplete(() {
      _inFlight.remove(key);
    });
  }

  static Future<dynamic> _send(String method, String path, {Map<String, dynamic>? body, bool retried = false}) async {
    final exempt = _isAuthExempt(path);
    if (!exempt) await _ensureFreshToken();
    final uri = Uri.parse('$_base$path');
    final headers = _headers();
    final encoded = body != null ? jsonEncode(body) : null;
    final Future<http.Response> pending = switch (method) {
      'GET' => http.get(uri, headers: headers),
      'POST' => http.post(uri, headers: headers, body: encoded),
      'PATCH' => http.patch(uri, headers: headers, body: encoded),
      'PUT' => http.put(uri, headers: headers, body: encoded),
      'DELETE' => http.delete(uri, headers: headers),
      _ => throw ApiException('지원하지 않는 요청이에요'),
    };
    final http.Response res;
    try {
      res = await pending.timeout(_timeoutFor(path));
    } on TimeoutException {
      throw ApiException('서버 응답이 늦어지고 있어요. 잠시 후 다시 시도해주세요');
    } catch (_) {
      throw ApiException(_kNetworkError);
    }
    if (res.statusCode == 401 && UserSession.instance.token != null && !exempt) {
      // 액세스 토큰이 만료됐다면 리프레시 토큰으로 새로 받아서 같은 요청을 한 번 더 보낸다
      if (!retried && UserSession.instance.refreshToken != null) {
        final result = await _refreshSession();
        if (result == _RefreshResult.ok) {
          return _send(method, path, body: body, retried: true);
        }
        if (result == _RefreshResult.failed) {
          throw ApiException('로그인 상태를 확인하지 못했어요. 네트워크 상태를 확인해주세요.');
        }
      }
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
    throw ApiException(serverMessage(decoded['message'] as String?, '요청에 실패했어요'));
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
    final diff = clock.now().difference(dt);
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
  // [로컬 패치] 백엔드 enum이 새 5종으로 바뀌어서 전송 값을 맞춤
  static const _categoryToBackend = {
    '펜션': 'PENSION',
    '식당': 'RESTAURANT',
    '전세버스': 'CHARTER_BUS',
    '워크숍': 'WORKSHOP',
    '파티룸': 'PARTY_ROOM',
    // 이전 화면에서 전달될 수 있는 값도 호환
    '숙소': 'PENSION', '버스': 'CHARTER_BUS', '케이터링': 'RESTAURANT',
  };
  // 백엔드 enum은 PENSION/CHARTER_BUS/RESTAURANT/WORKSHOP/PARTY_ROOM. 옛 값(ACCOMMODATION 등)은 예전 데이터를 읽을 때만 대비해 남겨 둔다.
  // 사용자에게는 SPACE HUB의 5개 서비스 카테고리로 노출한다.
  static const _catLabels = {
    'ACCOMMODATION': '펜션', 'BUS': '전세버스', 'EQUIPMENT': '워크숍', 'CATERING': '식당', 'ETC': '파티룸',
    'PENSION': '펜션', 'RESTAURANT': '식당', 'CHARTER_BUS': '전세버스', 'WORKSHOP': '워크숍', 'PARTY_ROOM': '파티룸',
  };
  static const _catEmojis = {
    'ACCOMMODATION': '🏡', 'BUS': '🚌', 'EQUIPMENT': '🧩', 'CATERING': '🍽️', 'ETC': '🎉',
    'PENSION': '🏡', 'RESTAURANT': '🍽️', 'CHARTER_BUS': '🚌', 'WORKSHOP': '🧩', 'PARTY_ROOM': '🎉',
  };
  static String _catLabel(String backend) => _catLabels[backend] ?? '기타';
  static String _catEmoji(String backend) => _catEmojis[backend] ?? '📋';

  // ── 시연용 데모 데이터 (lib/services/demo_catalog.dart) → 화면 모델 ──
  static String _demoDay(int offsetDays) {
    final d = clock.now().add(Duration(days: offsetDays));
    return '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';
  }

  static List<ServiceItem> _demoServiceItems() {
    var n = 0;
    return demoServices.map((d) {
      n++;
      final style = _categoryStyle(_categoryToBackend[d.category] ?? 'ETC');
      final reviews = [
        for (var i = 0; i < d.reviews.length; i++)
          ReviewItem(id: 'demo-r-$n-$i', name: d.reviews[i].guest, date: _demoDay(-(i * 9 + 4)), rating: d.reviews[i].rating.toDouble(), comment: d.reviews[i].comment),
      ];
      final avg = reviews.isEmpty ? 0.0 : reviews.map((r) => r.rating).reduce((a, b) => a + b) / reviews.length;
      final options = [
        for (var i = 0; i < d.options.length; i++)
          ServiceOptionData(
            id: 'demo-opt-$n-$i', name: d.options[i].name, description: d.options[i].description, price: d.options[i].price,
            capacity: d.options[i].capacity, baseCapacity: d.options[i].baseCapacity, amenities: d.options[i].amenities,
          ),
      ];
      final minPrice = options.map((o) => o.price).reduce((a, b) => a < b ? a : b);
      // 실서버 시드(test/tools/seed_demo_photos_test.dart)와 같은 대표 사진 — 번호는 demoServices 순서
      final photo = 'asset:assets/demo_photos/${n.toString().padLeft(2, '0')}.jpg';
      return ServiceItem(
        imageUrl: photo, images: [ImageItem(id: 'demo-img-$n', url: photo)],
        id: 'demo-svc-$n', title: d.title, location: d.region, price: '₩${_formatWon(minPrice)}~',
        score: avg.toStringAsFixed(1), reviewCount: '${reviews.length}', tag: '', tagColor: style.$1, cardColor: style.$2,
        icon: style.$3, category: d.category, chips: d.highlights, hostName: d.host, hostBadge: '사장님',
        description: d.description, highlights: d.highlights, reviews: reviews, options: options,
      );
    }).toList();
  }

  static List<PostData> _demoPostItems() {
    const colors = [AppColors.primary, AppColors.green, AppColors.orange, AppColors.blue];
    var n = 0;
    return demoRequests.map((d) {
      n++;
      final start = _demoDay(d.daysAhead);
      // 첫 요청은 Mock 데모 계정(userId 1)의 글 — 실서버 시연 계정(demo-guest-1)처럼 홈 "진행 중"에 제안이 온 요청이 보이게
      final mine = n == 1;
      return PostData(
        id: 'demo-post-$n', title: d.title, cat: d.category, catEmoji: catMeta(d.category).emoji, loc: d.region,
        count: '${d.people}명', budget: '${d.budgetMan}만원', bidCount: d.bids.length,
        authorName: mine ? _mockNames['demo@spacehub.local']! : d.author, authorBadge: '손님',
        detail: d.detail, deadline: start, schedule: d.nights == 0 ? start : '$start — ${_demoDay(d.daysAhead + d.nights)}',
        tags: d.tags, status: 'RECRUITING', userId: mine ? 1 : 9000 + n,
        bids: [
          for (var i = 0; i < d.bids.length; i++)
            BidItem(
              id: 'demo-bid-$n-$i', hostName: d.bids[i].host, badge: '사장님', price: '₩${_formatWon(d.bids[i].priceMan * 10000)}',
              message: d.bids[i].message, time: '${i + 2}시간 전', color: colors[i % colors.length],
            ),
        ],
      );
    }).toList();
  }

  // 카테고리 색·아이콘은 홈 카테고리(kCategories)와 같게 — 전에는 따로 정해 홈의 초록 펜션이 서비스 화면에서는 파랑,
  // 주황 식당이 노랑, 보라 워크숍이 주황, 분홍 파티룸이 초록이었다
  static (Color, Color, IconData) _categoryStyle(String backend) {
    final name = switch (backend) {
      'ACCOMMODATION' || 'PENSION' => '펜션',
      'BUS' || 'CHARTER_BUS' => '전세버스',
      'EQUIPMENT' || 'WORKSHOP' => '워크숍',
      'CATERING' || 'RESTAURANT' => '식당',
      'ETC' || 'PARTY_ROOM' => '파티룸',
      _ => null,
    };
    if (name == null) return (AppColors.green, AppColors.green3, Icons.category_rounded);
    final m = catMeta(name);
    return (m.color, m.tint, m.icon);
  }

  // ── 인증 ──────────────────────────────────────
  static Future<bool> login(String email, String password) async {
    if (isMockMode) {
      final normalizedEmail = email.trim().toLowerCase();
      final prefs = await SharedPreferences.getInstance();
      final savedPassword = prefs.getString('mock_password_$normalizedEmail');
      final expectedPassword = _mockUsers[normalizedEmail] ?? savedPassword;
      if (expectedPassword != password) return false;
      final savedName = prefs.getString('mock_name_$normalizedEmail');
      UserSession.instance.setUser(
        name: _mockNames[normalizedEmail] ?? savedName ?? normalizedEmail.split('@').first,
        email: normalizedEmail,
        token: 'mock-token-${normalizedEmail.hashCode}',
        userId: _mockUserId(normalizedEmail),
      );
      _sessionExpiredHandled = false;
      return true;
    }
    try {
      lastAuthError = null;
      final data = await _request('POST', '/users/login', body: {'email': email, 'password': password}) as Map<String, dynamic>;
      UserSession.instance.setUser(
        name: data['name'] as String,
        email: data['email'] as String,
        token: data['token'] as String,
        userId: data['userId'] as int,
        refreshToken: data['refreshToken'] as String?,
        expiresInSeconds: (data['expiresIn'] as num?)?.toInt(),
      );
      _sessionExpiredHandled = false; // ✅ 새로 로그인 성공 시 다음 만료 감지를 위해 초기화
      return true;
    } catch (e) {
      lastAuthError = e is ApiException ? e.message : null;
      return false;
    }
  }

  static Future<bool> signUp(String name, String email, String password) async {
    if (isMockMode) {
      final normalizedEmail = email.trim().toLowerCase();
      final prefs = await SharedPreferences.getInstance();
      final existingPassword = prefs.getString('mock_password_$normalizedEmail');
      if (_mockUsers.containsKey(normalizedEmail) || existingPassword != null) {
        lastAuthError = '이미 사용 중인 이메일입니다.';
        return false;
      }
      _mockUsers[normalizedEmail] = password;
      _mockNames[normalizedEmail] = name.trim();
      await prefs.setString('mock_password_$normalizedEmail', password);
      await prefs.setString('mock_name_$normalizedEmail', name.trim());
      UserSession.instance.setUser(
        name: name.trim(),
        email: normalizedEmail,
        token: 'mock-token-${normalizedEmail.hashCode}',
        userId: _mockUserId(normalizedEmail),
      );
      _sessionExpiredHandled = false;
      return true;
    }
    try {
      lastAuthError = null;
      await _request('POST', '/users/signup', body: {'name': name, 'email': email, 'password': password});
      // 회원가입 API는 토큰을 내려주지 않으므로 가입 직후 로그인해서 토큰 발급
      final ok = await login(email, password);
      // 가입은 됐는데 자동 로그인만 실패 — 다시 가입하면 "이미 사용 중"이 떠서 무엇을 해야 할지 몰랐다
      if (!ok) lastAuthError = signUpDoneLoginFailed;
      return ok;
    } catch (e) {
      lastAuthError = e is ApiException ? e.message : null;
      return false;
    }
  }

  static Future<bool> socialLogin(String provider) async {
    if (isMockMode) {
      throw ApiException('개발용 모드에서는 이메일 회원가입 또는 데모 계정으로 로그인해 주세요.');
    }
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
      refreshToken: data['refreshToken'] as String?,
      expiresInSeconds: (data['expiresIn'] as num?)?.toInt(),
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
      case 'AI_PICK_REQUEST':
      case 'HOST_INTEREST_RECEIVED':
      case 'KEYWORD_POST_MATCHED': // 키워드에 맞는 새 견적 요청글
        return 'quote';
      case 'MESSAGE_RECEIVED':
        return 'chat';
      case 'REVIEW_RECEIVED':
        return 'review';
      default:
        return 'system';
    }
  }

  static String _notifTitleFor(String backendType) {
    switch (backendType) {
      case 'AI_PICK_REQUEST': return '손님이 ${UserSession.instance.name}님을 기다려요!';
      case 'QUOTE_RECEIVED': return '새 제안이 도착했어요!';
      case 'QUOTE_ACCEPTED': return '견적이 수락됐어요!';
      case 'QUOTE_REJECTED': return '견적이 거절됐어요';
      case 'MESSAGE_RECEIVED': return '새 메시지가 도착했어요';
      case 'RESERVATION_CONFIRMED': return '예약이 확정됐어요!';
      case 'RESERVATION_CANCELLED': return '예약이 취소됐어요';
      case 'HOST_INTEREST_RECEIVED': return '손님이 관심을 보였어요!';
      case 'REVIEW_RECEIVED': return '새 리뷰가 달렸어요!';
      case 'KEYWORD_POST_MATCHED': return '키워드에 맞는 새 요청이 올라왔어요!';
      default: return '알림';
    }
  }

  static Future<List<NotifItem>> fetchNotifications() async {
    if (isMockMode) {
      return const [
        // 시연 계정의 실제 데이터로 이동한다: 내 요청(demo-post-1), 내 서비스(svc-1), 다른 손님 요청(demo-post-2)
        NotifItem(id: 'mock-notif-1', type: 'quote', title: '새로운 제안이 도착했어요!', body: '경영학과 MT 30명 펜션 찾아요에 제안이 도착했어요.', time: '20분 전', isRead: false, kind: 'QUOTE_RECEIVED', targetType: 'POST', targetId: 'demo-post-1'),
        NotifItem(id: 'mock-notif-3', type: 'review', title: '새 리뷰가 달렸어요!', body: '청주 숲속 독채 펜션에 새 리뷰가 등록됐어요.', time: '1시간 전', isRead: false, kind: 'REVIEW_RECEIVED', targetType: 'SERVICE', targetId: 'svc-1'),
        NotifItem(id: 'mock-notif-4', type: 'quote', title: '키워드에 맞는 새 요청이 올라왔어요!', body: "'단체' 키워드: 회사 송년회 40명 한식 단체석", time: '3시간 전', isRead: true, kind: 'KEYWORD_POST_MATCHED', targetType: 'POST', targetId: 'demo-post-2'),
        NotifItem(id: 'mock-notif-2', type: 'system', title: 'SPACE HUB에 오신 것을 환영해요', body: '조건을 올리고 사장님들의 제안을 한 번에 비교해 보세요.', time: '어제', isRead: false),
      ];
    }
    final list = await _request('GET', '/notifications') as List<dynamic>;
    return list.map((n) => notifFromServer(n as Map<String, dynamic>)).toList();
  }

  /// 손님에게 가는 서버 알림 중 사장님 말투인 것을 손님 화면 표현(요청·제안)으로 바꾼다.
  /// 서버 "○○님이 '제목' 게시글에 견적을 보냈습니다. …" → "○○님이 '제목' 요청에 제안을 보냈어요. …"
  /// 모양이 다르면(서버 문구가 바뀌면) 원문 그대로
  static String guestFriendlyNotifBody(String type, String message) {
    if (type != 'QUOTE_RECEIVED') return message;
    final m = RegExp(r"^(.+?)님이 '(.+)' 게시글에 견적을 보냈습니다\.?\s*(.*)$").firstMatch(message);
    if (m == null) return message;
    final rest = m.group(3)!.replaceAll('조율해보세요.', '조율해보세요');
    return "${m.group(1)}님이 '${m.group(2)}' 요청에 제안을 보냈어요.${rest.isEmpty ? '' : ' $rest'}";
  }

  /// 백엔드 알림 JSON 한 건 → NotifItem (REST 목록 / 소켓 실시간 수신 공용)
  static NotifItem notifFromServer(Map<String, dynamic> m) {
    final type = m['type'] as String? ?? '';
    return NotifItem(
      id: '${m['notificationId']}',
      type: _notifTypeFor(type),
      title: _notifTitleFor(type),
      body: guestFriendlyNotifBody(type, m['message'] as String? ?? ''),
      time: _relativeTime(m['createdAt'] as String? ?? ''),
      isRead: m['isRead'] as bool? ?? false,
      kind: type,
      targetType: m['targetType'] as String?,
      targetId: m['targetId'] == null ? null : '${m['targetId']}',
    );
  }

  // ── AI 픽 ─────────────────────────────────────
  // 명세: docs/ai_pick_api.md

  /// 조건(자연어 + 정리된 조건)에 맞는 서비스 추천.
  /// Mock 모드에서는 null을 돌려주고, 화면이 로컬 데모 매칭을 쓴다.
  static Future<List<AiMatchItem>?> fetchAiMatches({
    required String query,
    String? category,
    required Map<String, dynamic> conditions,
  }) async {
    if (isMockMode) return null;
    var list = await _request('POST', '/ai-pick/matches', body: {
      'query': query,
      'category': ?_categoryToBackend[category],
      'conditions': _jsonSafe(conditions),
    }) as List<dynamic>;
    // 전시 빌드만: 펜션 문장이면 운영의 "e2e 펜션"이 추천 카드로 나올 수 있다 — fetchServices와 같은 규칙
    if (const bool.fromEnvironment('DEMO_ACCOUNTS')) {
      list = list.where((e) => !isE2eTestTitle((e as Map<String, dynamic>)['title'] as String? ?? '')).toList();
    }
    return list.map((e) {
      final m = e as Map<String, dynamic>;
      final minPrice = (m['minPrice'] as num?)?.toInt() ?? 0;
      final unit = m['priceUnit'] as String? ?? '';
      return AiMatchItem(
        serviceId: '${m['serviceId']}',
        category: _catLabel(m['category'] as String? ?? 'ETC'),
        title: m['title'] as String? ?? '',
        region: m['region'] as String? ?? '',
        priceLabel: minPrice > 0 ? '${unit.isEmpty ? '' : '$unit '}${_manWon(minPrice)}~' : '가격 문의',
        rating: (m['averageRating'] as num?)?.toDouble() ?? 0,
        reviewCount: (m['reviewCount'] as num?)?.toInt() ?? 0,
        score: (m['score'] as num?)?.toDouble() ?? 0,
        matchPercent: (m['matchPercent'] as num?)?.toInt(),
        matched: (m['matchedKeywords'] as List<dynamic>? ?? const []).map((e) => '$e').toList(),
        missed: (m['missedKeywords'] as List<dynamic>? ?? const []).map((e) => '$e').toList(),
      );
    }).toList();
  }

  /// 선택한 서비스의 호스트들에게 AI 픽 요청 알림 전송 → 실제로 보낸 호스트 수
  static Future<int> sendAiPickNotifications({
    required String query,
    String? category,
    required Map<String, dynamic> conditions,
    required List<String> serviceIds,
    String? postId, // 이미 올린 요청을 보여 줄 때 — 서버가 알림 대상을 이 요청으로 잡으면 사장님이 누르자마자 요청이 열린다 (backend_todo "요청 보여 주기")
  }) async {
    if (isMockMode) {
      await Future.delayed(const Duration(milliseconds: 600));
      // 요청 보여 주기는 손님 폰 장면 — 사장님 알림(내가 받는 흉내)은 AI 픽 화면에서만 흘린다
      if (postId == null) _mockIncomingAiPick();
      return serviceIds.length;
    }
    final data = await _request('POST', '/ai-pick/notifications', body: {
      'postId': ?int.tryParse(postId ?? ''),
      'query': query,
      'category': ?_categoryToBackend[category],
      'conditions': _jsonSafe(conditions),
      'serviceIds': serviceIds.map((id) => int.tryParse(id) ?? id).toList(),
    }) as Map<String, dynamic>;
    return (data['sentCount'] as num?)?.toInt() ?? serviceIds.length;
  }

  /// 실시간으로 들어온 알림 (소켓 / 폴링 / Mock 시뮬레이션) — NotificationService가 구독
  static final incomingNotifs = StreamController<NotifItem>.broadcast();

  // 🔄 Mock 전용 — 백엔드가 붙으면 호스트 쪽 소켓으로 실제 알림이 들어온다.
  // 데모에서 4번(호스트 알림) 화면을 볼 수 있도록 잠시 뒤 내게 호스트 알림을 흘려보낸다.
  static void _mockIncomingAiPick() {
    Future.delayed(const Duration(seconds: 4), () {
      incomingNotifs.add(notifFromServer({
        'notificationId': 'mock-aipick-${DateTime.now().millisecondsSinceEpoch}',
        'type': 'AI_PICK_REQUEST',
        'message': '지금 확인하고 손님과 매칭을 시작해보세요',
        'createdAt': clock.now().toIso8601String(),
        'isRead': false,
      }));
    });
  }

  static String _manWon(int won) {
    final v = won / 10000;
    return '${v == v.roundToDouble() ? v.round() : v.toStringAsFixed(1)}만원';
  }

  /// DateTime 등 JSON으로 못 보내는 값을 문자열로 바꾼다
  static dynamic _jsonSafe(dynamic v) {
    if (v is DateTime) return _isoDate(v);
    if (v is Map) return v.map((k, e) => MapEntry('$k', _jsonSafe(e)));
    if (v is List) return v.map(_jsonSafe).toList();
    return v;
  }

  /// 알림을 읽음으로 — 앱 전체가 보는 kNotifs를 바꾸고(홈 종 배지가 줄어든다) 안 읽었던 것만 서버에 알린다.
  /// 전에는 알림 화면만 따로 읽음을 들고 있어, 다 읽고 나와도 홈 배지 숫자가 앱을 다시 켤 때까지 그대로였다
  static void markNotifsRead(bool Function(NotifItem n) test) {
    var changed = false;
    for (var i = 0; i < kNotifs.length; i++) {
      final n = kNotifs[i];
      if (n.isRead || !test(n)) continue;
      kNotifs[i] = n.asRead();
      changed = true;
      markNotifRead(n.id);
    }
    if (changed) notifsRevision.value++;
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
  /// 자동 테스트(backend_e2e_test 등)가 운영에 남긴 글 제목 — "e2e 요청 …", "e2e 거절 요청" 모양
  static bool isE2eTestTitle(String title) => title.trimLeft().toLowerCase().startsWith('e2e ');

  static Future<List<PostData>> fetchPosts() async {
    if (isMockMode) return List<PostData>.unmodifiable(_mockPosts);
    // 실패하면 예외를 던진다 — 빈 목록으로 바꿔 돌려주면 "글이 없는 것"처럼 보여서 장애를 알아챌 수 없음
    var list = await _request('GET', '/posts') as List<dynamic>;
    // 전시 빌드(DEMO_ACCOUNTS)만: 운영 DB에 남은 자동 테스트 글("e2e 요청 …", "<script>" 제목)을 관람객에게 숨긴다.
    // 진짜 정리는 cleanup_e2e.sql — 그게 늦어져도 첫인상이 깨지지 않게 하는 안전장치 (11/15 운영 읽기에서 13건)
    if (const bool.fromEnvironment('DEMO_ACCOUNTS')) {
      list = list.where((p) => !isE2eTestTitle((p as Map<String, dynamic>)['title'] as String? ?? '')).toList();
    }
    myRejectedQuotePosts.clear(); // 전체 목록을 새로 받을 때 다시 채운다 (계정이 바뀌어도 남지 않게)
    myRejectedHostIds.clear();
    return await Future.wait(list.map((p) => _toPostData(p as Map<String, dynamic>)));
  }

  static Future<PostData> _toPostData(Map<String, dynamic> m) async {
    final postId = m['postId'];
    final category = m['category'] as String? ?? 'ETC';
    List<dynamic> quotes = [];
    // 견적 조회가 실패하면(여러 글을 한꺼번에 받다 하나만 시간 초과 등) 견적 0개로 보이면 안 된다 — 손님에겐 "제안 0개",
    // 이미 견적을 보낸 사장님에겐 다시 "견적 보내기"(서버는 중복으로 거절)가 떴다 → 앞서 받아 둔 같은 글의 견적을 그대로 쓴다
    PostData? previous;
    try {
      quotes = await _request('GET', '/quotes?postId=$postId') as List<dynamic>;
    } catch (_) {
      previous = kPosts.where((p) => p.id == '$postId').firstOrNull;
    }
    const bidColors = [AppColors.primary, AppColors.green, AppColors.orange, AppColors.blue];
    final bids = <BidItem>[...?previous?.bids];
    // 백엔드 L-05: 손님이 하나를 수락하면 서버가 나머지 견적을 REJECTED로 바꾼다 — 손님이 거절한 게 아니다
    final someoneAccepted = quotes.any((q) => (q as Map<String, dynamic>)['status'] == 'ACCEPTED');
    for (var i = 0; i < quotes.length; i++) {
      final qm = quotes[i] as Map<String, dynamic>;
      if (qm['status'] == 'REJECTED') {
        // 거절한 견적은 다시 수락할 수 없어 목록에서 뺀다. 다만 내가 보낸 견적이 거절됐다면 기억해 둔다 —
        // 안 그러면 사장님 화면에 "견적 보내기"가 다시 나오는데 서버는 같은 글에 두 번째 견적을 받지 않는다
        if (qm['hostId'] != null && qm['hostId'] == UserSession.instance.userId) myRejectedQuotePosts.add('$postId');
        // 내 요청에서 내가 거절한 사장님 — 다른 제안을 수락해 자동으로 거절된 곳(L-05)은 빼야 다음 요청 추천에서 사라지지 않는다
        if (!someoneAccepted && qm['hostId'] is int && m['userId'] != null && m['userId'] == UserSession.instance.userId) myRejectedHostIds.add(qm['hostId'] as int);
        continue;
      }
      bids.add(BidItem(
        id: '${qm['quoteId']}',
        hostId: qm['hostId'] as int?,
        status: qm['status'] as String?,
        hostName: qm['hostName'] as String,
        badge: '사장님',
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
      authorBadge: '손님',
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
        'startDate': ?startDate,
        'endDate': ?endDate,
        'headcount': int.tryParse(data['headcount'] ?? '') ?? 1,
        'budget': int.tryParse(data['budget'] ?? '') ?? 0,
        'category': _categoryToBackend[data['cat']] ?? 'PARTY_ROOM',
      }) as Map<String, dynamic>;
    return await _toPostData(created);
  }

  /// 예외를 사용자에게 보여줄 문장으로 바꾼다 (서버가 준 message 우선, 네트워크 오류 등은 기본 문구)
  /// 서버 오류 문구를 사람 말로 — 입력 검증 오류는 "headcount: 인원수는 1명 이상이어야 합니다."처럼 영어 필드명이 앞에 붙어 와서
  /// 요청서·견적·옵션 폼에 그대로 보였다. 앞의 "필드명: "만 뗀다
  static String serverMessage(String? raw, String fallback) {
    final m = raw?.trim() ?? '';
    if (m.isEmpty) return fallback;
    final stripped = m.replaceFirst(RegExp(r'^[A-Za-z][A-Za-z0-9_.\[\]]*:\s*'), '');
    return stripped.isEmpty ? fallback : stripped;
  }

  static String errorMessage(Object e, {String fallback = '요청을 처리하지 못했어요. 잠시 후 다시 시도해주세요.'}) =>
      e is ApiException ? e.message : fallback;

  /// 게시글 작성자가 특정 견적을 수락 — 백엔드가 자동으로 채팅방 생성 + 게시글 마감
  static Future<void> acceptQuote(String quoteId) async {
    if (isMockMode) {
      _mockAccept(quoteId);
      return;
    }
    await _request('PATCH', '/quotes/$quoteId/accept');
  }

  // ── Mock 전용: 제안 수락 → 예약 생성 + 채팅방 생성 ─────────────
  static final List<Map<String, dynamic>> _mockReservations = [];

  /// 테스트용 — 시간이 흘러 Mock 손님 예약의 이용이 모두 끝났다 (리뷰는 이용이 끝나야 쓸 수 있다)
  static void debugEndMockStays() {
    final today = _isoDate(clock.now());
    final yesterday = _isoDate(clock.now().subtract(const Duration(days: 1)));
    for (final r in _mockReservations) {
      r['startDate'] = yesterday;
      r['endDate'] = today;
    }
  }
  static final List<ChatRoom> _mockChatRooms = [];
  static final List<Map<String, dynamic>> _mockSentQuotes = [];

  /// 호스트 화면 시연용 예약 — 확정 대기 2건, 결제까지 끝난 확정 1건, 견적 수락 후 손님 결제 대기 1건
  static final List<Map<String, dynamic>> _mockHostReservations = () {
    String day(int after) => clock.now().add(Duration(days: after)).toIso8601String().substring(0, 10);
    // 데모 계정 본인 서비스(svc-1 청주 숲속 독채 펜션)의 옵션으로 — 전에는 없는 서비스·옵션 이름이라 "내 서비스"와 어긋났다.
    // 견적 수락 예약은 실서버처럼 서비스 없이 요청 제목이 옵션 자리에 온다
    Map<String, dynamic> item(String id, String guest, String option, int after, int people, int price, String status, String payment, {String? service = '청주 숲속 독채 펜션'}) => {
      'reservationId': id,
      'guestName': guest,
      'serviceTitle': service ?? option, // 실서버도 견적 수락 예약은 요청 제목을 둘 다에 준다
      if (service == null) 'quoteId': 'demo-quote-$id',
      // 실서버처럼 바로 예약은 옵션 번호를 준다 — 예약 기록이 있는 옵션은 삭제를 막는 데 쓴다
      if (service != null) 'optionId': option == '별채 (소규모)' ? 'opt-1b' : 'opt-1',
      'optionName': option,
      'startDate': day(after),
      'endDate': day(after + 1),
      'headcount': people,
      'price': price,
      'reservationStatus': status,
      'paymentStatus': payment,
    };
    return [
      item('mock-host-res-1', '박서연', '독채 전체 (복층)', 10, 18, 250000, 'PENDING', 'PAID'),
      item('mock-host-res-2', '이도윤', '별채 (소규모)', 18, 8, 150000, 'PENDING', 'PENDING'),
      item('mock-host-res-3', '최지우', '독채 전체 (복층)', 5, 20, 250000, 'CONFIRMED', 'PAID'),
      item('mock-host-res-4', '정하늘', '경영학과 MT 30명 펜션 찾아요', 16, 30, 950000, 'CONFIRMED', 'PENDING', service: null), // 손님이 견적을 수락했지만 아직 결제 전
    ];
  }();
  static final Map<String, List<Map<String, dynamic>>> _mockMessages = {};
  static void mockPutMessages(String roomId, List<Map<String, dynamic>> messages) => _mockMessages[roomId] = List.of(messages);
  /// 테스트용: 사장님 받은 예약에 한 건 더 (지난 예약처럼 기본 Mock에 없는 장면)
  static void mockPutHostReservation(Map<String, dynamic> r) => _mockHostReservations.add(r);
  /// 테스트용: 손님 내 예약에 한 건 더 (이용 끝난 결제 완료 예약 등)
  static void mockPutReservation(Map<String, dynamic> r) => _mockReservations.add(r);

  static int _digits(String s) => int.tryParse(s.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;

  static void _mockAccept(String quoteId) {
    for (final post in kPosts) {
      for (final bid in post.bids) {
        if (bid.id != quoteId) continue;
        if (_mockReservations.any((r) => r['quoteId'] == quoteId)) return;
        final dates = RegExp(r'\d{4}\.\d{2}\.\d{2}').allMatches(post.schedule ?? '').map((m) => m.group(0)!.replaceAll('.', '-')).toList();
        final today = clock.now().add(const Duration(days: 14)).toIso8601String().substring(0, 10);
        final start = dates.isNotEmpty ? dates.first : today;
        final end = dates.length > 1 ? dates[1] : start;
        final price = _digits(bid.price);
        _mockReservations.insert(0, {
          'quoteId': quoteId,
          'postId': post.id,
          'hostName': bid.hostName,
          'reservationId': 'mock-res-${_mockReservations.length + 1}',
          'optionName': post.title, // 실서버처럼 요청 제목 — 사장님 이름은 예약 카드의 다음 줄(hostName)에 따로 보인다
          'startDate': start,
          'endDate': end,
          'headcount': _digits(post.count) == 0 ? 1 : _digits(post.count),
          'price': price,
          'reservationStatus': 'CONFIRMED', // 서버와 같다 — 수락이 곧 합의, 결제만 남는다
          'paymentStatus': 'PENDING',
          'hostId': 0,
        });
        // 실서버처럼 글은 마감, 이 제안은 수락됨 — 목록이 "수락함"으로, 사장님 화면이 "수락됐어요"로 보인다
        final pi = _mockPosts.indexWhere((p) => p.id == post.id);
        if (pi >= 0) {
          _mockPosts[pi] = _mockPosts[pi].copyWith(status: 'CLOSED', bids: [
            for (final b in _mockPosts[pi].bids)
              b.id == quoteId
                  ? BidItem(id: b.id, hostId: b.hostId, status: 'ACCEPTED', hostName: b.hostName, badge: b.badge, price: b.price, message: b.message, time: b.time, color: b.color)
                  : b,
          ]);
        }
        _mockChatRooms.removeWhere((r) => r.quoteId == quoteId); // 제안이 올 때 생긴 방을 수락한 방으로 바꾼다
        _mockChatRooms.insert(0, ChatRoom(
          id: 'mock-room-$quoteId',
          postId: post.id,
          postTitle: post.title,
          hostName: bid.hostName,
          hostType: '${post.catEmoji} ${post.cat}', // 실서버 방과 같은 표기
          lastMessage: '제안을 수락하셨어요. 세부 일정을 조율해보세요!',
          time: '방금',
          color: bid.color,
          icon: Icons.storefront_rounded,
          isOnline: false, // 접속 상태는 서버에 없다 — Mock만 초록 점이 떠 실서버와 달랐다
          quotePrice: bid.price,
          quotePeriod: start == end ? start.replaceAll('-', '.') : '${start.replaceAll('-', '.')} — ${end.replaceAll('-', '.')}',
          quotePeople: post.count,
          quoteDescription: bid.message,
          quoteId: quoteId,
          quoteStatus: 'ACCEPTED',
        ));
        return;
      }
    }
  }

  static Future<void> rejectQuote(String quoteId) async {
    if (isMockMode) {
      // 다시 불러와도 거절한 제안이 돌아오지 않게 (실서버는 REJECTED로 바뀌어 목록에서 빠진다)
      // 데모 글의 제안 목록은 고정 리스트라 직접 지울 수 없다 — 제안을 뺀 새 글로 바꾼다
      // (전에는 removeWhere가 UnsupportedError를 던져 데모에서 "제안 거절에 실패했어요"가 떴다)
      for (var i = 0; i < _mockPosts.length; i++) {
        final p = _mockPosts[i];
        if (p.bids.any((b) => b.id == quoteId)) {
          _mockPosts[i] = p.copyWith(bids: p.bids.where((b) => b.id != quoteId).toList());
        }
      }
      return;
    }
    await _request('PATCH', '/quotes/$quoteId/reject');
  }

  /// 호스트가 게시글에 견적(가격+설명) 제출 — 제출과 동시에 백엔드가 채팅방 자동 생성
  /// 실패하면 ApiException — 이미 보낸 글, 마감된 글이면 서버의 이유를 그대로 보여준다.
  static Future<void> createQuote({required String postId, required int price, required String description}) async {
    if (isMockMode) {
      if (_mockSentQuotes.any((q) => q['postId'] == postId)) throw ApiException('이미 견적을 제출했습니다.');
      final i = _mockPosts.indexWhere((p) => p.id == postId);
      final quoteId = 'mock-quote-${_mockSentQuotes.length + 1}';
      _mockSentQuotes.insert(0, {
        'quoteId': quoteId,
        'postId': postId,
        'postTitle': i >= 0 ? _mockPosts[i].title : '요청',
        'hostId': UserSession.instance.userId,
        'price': price,
        'description': description,
        'status': 'PENDING',
      });
      if (i >= 0) {
        final post = _mockPosts[i];
        _mockPosts[i] = post.copyWith(bids: [
          ...post.bids,
          BidItem(id: quoteId, hostName: UserSession.instance.name, badge: '사장님', price: '₩${_formatWon(price)}', message: description, time: '방금', color: AppColors.primary, hostId: UserSession.instance.userId),
        ]);
        // 실서버처럼 견적을 보내면 그 손님과의 방이 생긴다 — 사장님 쪽 방(isGuest: false), 상대 이름은 손님 (Q304)
        _mockChatRooms.insert(0, ChatRoom(
          id: 'mock-room-$quoteId',
          postId: post.id,
          postTitle: post.title,
          hostName: post.authorName,
          hostType: '${post.catEmoji} ${post.cat}',
          lastMessage: '보낸 견적 ₩${_formatWon(price)}',
          time: '방금',
          color: AppColors.primary,
          icon: Icons.person_rounded,
          isOnline: false,
          isGuest: false,
          quotePrice: '₩${_formatWon(price)}',
          quotePeriod: post.schedule,
          quotePeople: post.count,
          quoteDescription: description,
          quoteId: quoteId,
          quoteStatus: 'PENDING',
        ));
      }
      return;
    }
    await _request('POST', '/quotes?postId=$postId', body: {'price': price, 'description': description});
  }

  /// 내가 호스트로 운영하는 서비스의 카테고리 — 맞는 요청을 골라 보여주는 데 쓴다
  static Set<String> myServiceCategories() {
    if (isMockMode) return _mockMyServices.map((s) => s.category).toSet();
    final me = UserSession.instance.userId;
    if (me == null) return const {};
    return kServices.where((s) => s.hostId == me).map((s) => s.category).toSet();
  }

  /// 호스트가 보낸 견적 수정 — 서버는 대기 중인 견적만 받는다. 실패하면 ApiException
  static Future<void> updateQuote({required String quoteId, required int price, required String description}) async {
    if (isMockMode) {
      final q = _mockSentQuotes.firstWhere((e) => e['quoteId'] == quoteId, orElse: () => throw ApiException('견적을 찾을 수 없습니다.'));
      q['price'] = price;
      q['description'] = description;
      _patchBid(_mockPosts, quoteId, price, description);
    } else {
      await _request('PATCH', '/quotes/$quoteId', body: {'price': price, 'description': description});
    }
    // 화면이 쓰는 요청글 캐시도 고친다 — 안 고치면 요청 상세에 고치기 전 금액이 남는다
    if (_patchBid(kPosts, quoteId, price, description)) postsRevision.value++;
  }

  /// 목록에서 그 견적이 들어 있는 요청글의 금액·설명을 바꾼다. 바꾼 글이 있으면 true
  static bool _patchBid(List<PostData> posts, String quoteId, int price, String description) {
    var changed = false;
    for (var i = 0; i < posts.length; i++) {
      if (!posts[i].bids.any((b) => b.id == quoteId)) continue;
      posts[i] = posts[i].copyWith(bids: [
        for (final b in posts[i].bids)
          b.id == quoteId
              ? BidItem(id: b.id, hostId: b.hostId, status: b.status, hostName: b.hostName, badge: b.badge, price: '₩${_formatWon(price)}', message: description, time: b.time, color: b.color)
              : b,
      ]);
      changed = true;
    }
    return changed;
  }

  /// 내가(호스트로서) 제출한 견적 목록
  static Future<List<Map<String, dynamic>>> fetchMyQuotes() async {
    if (isMockMode) return _mockSentQuotes.map((q) => Map<String, dynamic>.from(q)).toList();
    final list = await _request('GET', '/quotes/me') as List<dynamic>;
    return newestById(list.cast<Map<String, dynamic>>(), 'quoteId');
  }

  /// 서버 목록(정렬 없음 = 오래된 것부터)을 번호가 큰 것(최신)부터. 번호가 아니면 받은 순서 그대로
  static List<Map<String, dynamic>> newestById(List<Map<String, dynamic>> list, String key) {
    final ids = list.map((m) => int.tryParse('${m[key]}')).toList();
    if (ids.any((id) => id == null)) return list;
    final order = List<int>.generate(list.length, (i) => i)..sort((a, b) => ids[b]!.compareTo(ids[a]!));
    return [for (final i in order) list[i]];
  }

  /// 화면의 카테고리 이름 → 서버 코드
  static String? categoryCode(String label) => _categoryToBackend[label];

  // ── 게시글 임시저장 ─────────────────────────────
  static Future<Map<String, dynamic>?> fetchDraft() async {
    if (isMockMode) {
      return _mockPostDraft == null ? null : Map<String, dynamic>.from(_mockPostDraft!);
    }
    try {
      return await _request('GET', '/post-drafts/me') as Map<String, dynamic>?;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> saveDraft(Map<String, dynamic> data) async {
    if (isMockMode) {
      _mockPostDraft = Map<String, dynamic>.from(data);
      return true;
    }
    try {
      await _request('PUT', '/post-drafts/me', body: data);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> deleteDraft() async {
    if (isMockMode) {
      _mockPostDraft = null;
      return;
    }
    try {
      await _request('DELETE', '/post-drafts/me');
    } catch (_) {}
  }

  // ── 사용자 ────────────────────────────────────
  static Future<Map<String, String>> fetchMe() async {
    if (isMockMode) return {'name': UserSession.instance.name, 'email': UserSession.instance.email, 'phone': UserSession.instance.phone};
    final data = await _request('GET', '/users/me') as Map<String, dynamic>;
    return {'name': data['name'] as String, 'email': data['email'] as String, 'phone': data['phone'] as String? ?? ''};
  }

  /// 백엔드는 name/phone만 지원 (email/birth는 개념 자체가 없음 — 로컬 표시용으로만 유지)
  /// 실패하면 ApiException — 서버가 준 이유(이름 길이 등)를 화면에 그대로 보여 준다
  static Future<void> updateProfile({required String name, String? phone}) async {
    if (isMockMode) return;
    // 서버는 보낸 값으로 전화번호를 덮어쓴다 — 앱이 번호를 모르면 먼저 받아 지워지지 않게 한다
    final keep = phone == null || phone.isEmpty ? (await fetchMe())['phone'] : phone;
    await _request('PATCH', '/users/me', body: {'name': name, 'phone': keep});
  }

  /// 내가 등록한 게시글(견적 요청) 목록
  static Future<List<PostData>> fetchMyPosts() async {
    if (isMockMode) return _mockPosts.where((p) => p.authorName == UserSession.instance.name).toList();
    final list = await _request('GET', '/posts/me') as List<dynamic>;
    return await Future.wait(list.map((p) => _toPostData(p as Map<String, dynamic>)));
  }

  // ── 서비스/탐색 ────────────────────────────────
  static Future<List<ServiceItem>> fetchServices() async {
    if (isMockMode) return List<ServiceItem>.unmodifiable(_mockServices);
    // 실패하면 예외를 던진다 — 호출하는 쪽이 "서비스가 없음"과 "못 불러옴"을 구분한다
    var list = await _request('GET', '/services') as List<dynamic>;
    // 전시 빌드만: 운영에 남은 자동 테스트 서비스("e2e 펜션" 4건, 11/15)를 탐색·검색에서 숨긴다 — fetchPosts와 같은 규칙
    if (const bool.fromEnvironment('DEMO_ACCOUNTS')) {
      list = list.where((s) => !isE2eTestTitle((s as Map<String, dynamic>)['title'] as String? ?? '')).toList();
    }
    return await Future.wait(list.map((s) => _toServiceItem(s as Map<String, dynamic>)));
  }

  static List<ImageItem> imagesFromJson(dynamic images) =>
      (images as List<dynamic>? ?? []).map((i) {
        final im = i as Map<String, dynamic>;
        return ImageItem(id: '${im['imageId']}', url: im['url'] as String);
      }).toList();

  static ServiceOptionData optionFromJson(Map<String, dynamic> om) => ServiceOptionData(
    id: '${om['optionId']}',
    name: om['name'] as String,
    description: om['description'] as String?,
    price: om['price'] as int,
    capacity: om['capacity'] as int? ?? 1,
    baseCapacity: om['baseCapacity'] as int?,
    amenities: (om['amenities'] as List<dynamic>? ?? []).cast<String>(),
    imageUrl: om['imageUrl'] as String?,
    images: imagesFromJson(om['images']),
  );

  static ReviewItem reviewFromJson(Map<String, dynamic> rm) => ReviewItem(
    id: '${rm['reviewId']}',
    name: rm['guestName'] as String,
    date: _formatDate(rm['createdAt'] as String),
    rating: (rm['rating'] as num).toDouble(),
    comment: rm['content'] as String? ?? '',
  );

  static Future<ServiceItem> _toServiceItem(Map<String, dynamic> m) async {
    List<ReviewItem> reviews = [];
    try {
      // 서비스별 리뷰 — 호스트 전체 리뷰(/reviews/host)는 다른 서비스 리뷰가 섞인다
      final reviewList = await _request('GET', '/reviews/service/${m['serviceId']}') as List<dynamic>;
      reviews = reviewList.map((r) => reviewFromJson(r as Map<String, dynamic>)).toList();
    } catch (_) {
      // 리뷰 조회 실패해도 서비스 자체는 표시
    }
    return serviceFromJson(m, reviews);
  }

  /// 서비스 응답 + 그 서비스의 리뷰 → ServiceItem
  static ServiceItem serviceFromJson(Map<String, dynamic> m, List<ReviewItem> reviews) {
    final hostId = m['hostId'] as int;
    final category = m['category'] as String? ?? 'ETC';
    final style = _categoryStyle(category);

    final options = (m['options'] as List<dynamic>? ?? []).map((o) => optionFromJson(o as Map<String, dynamic>)).toList();
    final prices = options.map((o) => o.price).toList();
    final priceLabel = prices.isEmpty
        ? '가격 문의'
        : '₩${_formatWon(prices.reduce((a, b) => a < b ? a : b))}${prices.length > 1 ? '~' : ''}';

    // 응답의 averageRating은 호스트 전체 기준이라, 화면의 리뷰 목록과 맞게 서비스 리뷰로 계산한다
    final avg = reviews.isEmpty ? 0.0 : reviews.map((r) => r.rating).reduce((a, b) => a + b) / reviews.length;

    return ServiceItem(
      id: '${m['serviceId']}',
      title: m['title'] as String,
      location: m['region'] as String? ?? '',
      price: priceLabel,
      score: avg.toStringAsFixed(1),
      reviewCount: '${reviews.length}',
      tag: '',
      tagColor: style.$1,
      cardColor: style.$2,
      icon: style.$3,
      category: _catLabel(category),
      chips: options.take(3).map((o) => o.name).toList(),
      hostName: m['hostName'] as String,
      hostBadge: '사장님',
      description: m['description'] as String? ?? '',
      highlights: options.expand((o) => o.amenities).toSet().take(6).toList(), // 옵션들의 편의시설을 대표 특징으로
      reviews: reviews,
      options: options,
      hostId: hostId,
      imageUrl: m['imageUrl'] as String?,
      images: imagesFromJson(m['images']),
    );
  }

  /// 내가(호스트로서) 등록한 서비스 목록 — 실패 시 예외를 던져 호출부가 "없음"과 "로딩 실패"를 구분할 수 있게 함
  /// 내 서비스 개수만 — 마이페이지 배지용이라 서비스별 추가 조회(_toServiceItem)를 하지 않는다
  static Future<int> fetchMyServiceCount() async {
    if (isMockMode) return (await fetchMyServices()).length;
    final list = await _request('GET', '/services/me') as List<dynamic>;
    return list.length;
  }

  static Future<List<ServiceItem>> fetchMyServices() async {
    if (isMockMode) return _mockMyServices.toList(); // 데모 계정은 호스트 화면도 둘러볼 수 있게 서비스 2개를 가진 것으로
    final list = await _request('GET', '/services/me') as List<dynamic>;
    return await Future.wait(list.map((s) => _toServiceItem(s as Map<String, dynamic>)));
  }

  // ── Mock 모드: 서비스·옵션·사진을 메모리에서 바꾼다 (전시회 백업 APK에서 호스트 화면도 시연할 수 있게)
  static int _mockSeq = 100;
  static String _mockId(String prefix) => '$prefix-${_mockSeq++}';

  static ServiceItem _mockService(String serviceId) =>
      _mockServices.firstWhere((s) => s.id == serviceId, orElse: () => throw ApiException('서비스를 찾을 수 없어요'));

  static void _mockPut(ServiceItem next) {
    final i = _mockServices.indexWhere((s) => s.id == next.id);
    if (i >= 0) _mockServices[i] = next;
  }

  static ServiceOptionData _mockOption(String serviceId, String optionId) =>
      _mockService(serviceId).options.firstWhere((o) => o.id == optionId, orElse: () => throw ApiException('옵션을 찾을 수 없어요'));

  static void _mockPutOption(String serviceId, ServiceOptionData next) {
    final s = _mockService(serviceId);
    final options = s.options.map((o) => o.id == next.id ? next : o).toList();
    _mockPut(s.copyWith(options: options, price: _priceLabel(options)));
  }

  static String _priceLabel(List<ServiceOptionData> options) {
    if (options.isEmpty) return '가격 문의';
    final low = options.map((o) => o.price).reduce((a, b) => a < b ? a : b);
    return '₩${_formatWon(low)}${options.length > 1 ? '~' : ''}';
  }

  /// 사진 파일 → Mock용 data URI (서버 없이도 화면에 보이게)
  static Future<List<ImageItem>> _mockImages(List<XFile> files) async {
    final out = <ImageItem>[];
    for (final f in files) {
      final bytes = await f.readAsBytes();
      out.add(ImageItem(id: _mockId('img'), url: Uri.dataFromBytes(bytes, mimeType: 'image/jpeg').toString()));
    }
    return out;
  }

  static const maxImages = 10; // 서비스·옵션 각각 최대 장수 (백엔드 규칙과 같음)

  /// 옵션 상세 페이지 — 사진·편의시설·이미 예약된 기간·다른 옵션을 한 번에 받는다
  static Future<OptionDetail> fetchOptionDetail(String serviceId, String optionId) async {
    if (isMockMode) {
      final s = _mockService(serviceId);
      return OptionDetail(
        option: _mockOption(serviceId, optionId),
        priceUnit: priceUnitOf(s.category),
        otherOptions: s.options.where((o) => o.id != optionId).toList(),
      );
    }
    return optionDetailFromJson(await _request('GET', '/services/$serviceId/options/$optionId') as Map<String, dynamic>);
  }

  static OptionDetail optionDetailFromJson(Map<String, dynamic> m) => OptionDetail(
    option: optionFromJson(m),
    priceUnit: m['priceUnit'] as String? ?? '',
    bookedPeriods: (m['bookedPeriods'] as List<dynamic>? ?? []).map((p) {
      final pm = p as Map<String, dynamic>;
      return DateTimeRange(start: DateTime.parse(pm['startDate'] as String), end: DateTime.parse(pm['endDate'] as String));
    }).toList(),
    otherOptions: (m['otherOptions'] as List<dynamic>? ?? []).map((o) => optionFromJson(o as Map<String, dynamic>)).toList(),
  );

  /// 서비스 등록 — 성공 시 새 serviceId 반환
  static Future<String> createService({ // 실패하면 ApiException
    required String title,
    required String description,
    required String region,
    required String categoryLabel,
  }) async {
    if (isMockMode) {
      final style = _categoryStyle(_categoryToBackend[categoryLabel] ?? 'PARTY_ROOM');
      final id = _mockId('svc');
      _mockServices.insert(0, ServiceItem(
        id: id, title: title, location: region, price: '가격 문의', score: '0.0', reviewCount: '0', tag: '',
        tagColor: style.$1, cardColor: style.$2, icon: style.$3, category: categoryLabel, chips: const [],
        hostName: UserSession.instance.name, hostBadge: '사장님', description: description, highlights: const [], reviews: const [],
        hostId: UserSession.instance.userId, // 누구의 서비스인지 — 내 서비스 목록과 '내 서비스 제외'에 쓴다
      ));
      return id;
    }
    final data = await _request('POST', '/services', body: {
      'title': title,
      'description': description,
      'region': region,
      'category': _categoryToBackend[categoryLabel] ?? 'PARTY_ROOM',
    }) as Map<String, dynamic>;
    return data['serviceId'].toString();
  }

  static Future<bool> updateService({
    required String serviceId,
    required String title,
    required String description,
    required String region,
    required String categoryLabel,
  }) async {
    if (isMockMode) {
      _mockPut(_mockService(serviceId).copyWith(title: title, description: description, location: region, category: categoryLabel));
      return true;
    }
    await _request('PATCH', '/services/$serviceId', body: {
      'title': title,
      'description': description,
      'region': region,
      'category': _categoryToBackend[categoryLabel] ?? 'PARTY_ROOM',
    });
    return true;
  }

  static Future<bool> deleteService(String serviceId) async {
    if (isMockMode) {
      _mockServices.removeWhere((s) => s.id == serviceId);
      return true;
    }
    await _request('DELETE', '/services/$serviceId');
    return true;
  }

  /// 옵션 추가 — 새 optionId 반환. 실패하면 ApiException (서버 메시지를 그대로 보여주면 된다)
  static Future<String> addServiceOption({
    required String serviceId,
    required String name,
    required String description,
    required int price,
    required int capacity,
    int? baseCapacity,
    List<String> amenities = const [],
  }) async {
    if (isMockMode) {
      final s = _mockService(serviceId);
      final option = ServiceOptionData(id: _mockId('opt'), name: name, description: description, price: price, capacity: capacity, baseCapacity: baseCapacity, amenities: amenities);
      final options = [...s.options, option];
      _mockPut(s.copyWith(options: options, price: _priceLabel(options)));
      return option.id;
    }
    final data = await _request('POST', '/services/$serviceId/options', body: {
      'name': name,
      'description': description,
      'price': price,
      'capacity': capacity,
      'baseCapacity': baseCapacity,
      'amenities': amenities,
    }) as Map<String, dynamic>;
    return data['optionId'].toString();
  }

  /// 옵션 수정 — 모든 값을 새 값으로 바꾼다(사진은 그대로). 실패하면 ApiException.
  /// 끝나지 않은 예약이 있으면 가격을 바꿀 수 없고(409), 그 안내가 예외 메시지로 온다.
  static Future<void> updateServiceOption({
    required String serviceId,
    required String optionId,
    required String name,
    required String description,
    required int price,
    required int capacity,
    int? baseCapacity,
    List<String> amenities = const [],
  }) async {
    if (isMockMode) {
      final o = _mockOption(serviceId, optionId);
      _mockPutOption(serviceId, ServiceOptionData(id: o.id, name: name, description: description, price: price, capacity: capacity, baseCapacity: baseCapacity, amenities: amenities, imageUrl: o.imageUrl, images: o.images));
      return;
    }
    await _request('PATCH', '/services/$serviceId/options/$optionId', body: {
      'name': name,
      'description': description,
      'price': price,
      'capacity': capacity,
      'baseCapacity': baseCapacity,
      'amenities': amenities,
    });
  }

  static Future<bool> deleteServiceOption({required String serviceId, required String optionId}) async {
    if (isMockMode) {
      final s = _mockService(serviceId);
      final options = s.options.where((o) => o.id != optionId).toList();
      _mockPut(s.copyWith(options: options, price: _priceLabel(options)));
      return true;
    }
    await _request('DELETE', '/services/$serviceId/options/$optionId');
    return true;
  }

  /// 사진 여러 장 업로드 공통 — 파트 이름은 images. 응답(서비스 또는 옵션 전체)을 돌려준다.
  /// 실패하면 ApiException. 하나라도 형식이 맞지 않으면 서버가 한 장도 저장하지 않는다.
  static Future<Map<String, dynamic>> _uploadImages(String path, List<XFile> files, {bool retried = false}) async {
    await _ensureFreshToken();
    final request = http.MultipartRequest('POST', Uri.parse('$_base$path'));
    final token = UserSession.instance.token;
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    for (final file in files) {
      request.files.add(http.MultipartFile.fromBytes('images', await file.readAsBytes(), filename: file.name));
    }

    final http.Response res;
    try {
      res = await http.Response.fromStream(await request.send().timeout(const Duration(seconds: 60)));
    } on TimeoutException {
      throw ApiException('사진 업로드가 너무 오래 걸려요. 사진 수를 줄이거나 다시 시도해주세요');
    } catch (_) {
      throw ApiException(_kNetworkError);
    }
    if (res.statusCode == 401 && !retried && UserSession.instance.refreshToken != null) {
      if (await _refreshSession() == _RefreshResult.ok) {
        return _uploadImages(path, files, retried: true);
      }
    }
    // 413은 앞단 프록시가 JSON이 아닌 응답을 줄 수 있다
    if (res.statusCode == 413) throw ApiException('사진 용량이 너무 커요. 한 장에 10MB 이하로 올려주세요.');
    final Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } on FormatException {
      throw ApiException('사진 업로드에 실패했어요. 잠시 후 다시 시도해주세요.');
    }
    if (decoded['success'] != true) {
      throw ApiException(serverMessage(decoded['message'] as String?, '사진 업로드에 실패했어요'));
    }
    return decoded['data'] as Map<String, dynamic>;
  }

  /// 서비스 사진 추가 — 바뀐 뒤의 사진 목록을 돌려준다
  static Future<List<ImageItem>> addServiceImages(String serviceId, List<XFile> files) async {
    if (isMockMode) {
      final s = _mockService(serviceId);
      final images = [...s.images, ...await _mockImages(files)];
      _mockPut(s.copyWith(images: images));
      return images;
    }
    return imagesFromJson((await _uploadImages('/services/$serviceId/images', files))['images']);
  }

  static Future<List<ImageItem>> deleteServiceImage(String serviceId, String imageId) async {
    if (isMockMode) {
      final s = _mockService(serviceId);
      final images = s.images.where((i) => i.id != imageId).toList();
      _mockPut(s.copyWith(images: images));
      return images;
    }
    final data = await _request('DELETE', '/services/$serviceId/images/$imageId') as Map<String, dynamic>;
    return imagesFromJson(data['images']);
  }

  /// 사진 순서 변경 — 현재 사진 전부를 원하는 순서로 보낸다. 맨 앞이 대표 사진이 된다
  static Future<List<ImageItem>> reorderServiceImages(String serviceId, List<ImageItem> ordered) async {
    if (isMockMode) {
      _mockPut(_mockService(serviceId).copyWith(images: ordered));
      return ordered;
    }
    final data = await _request('PUT', '/services/$serviceId/images/order', body: {
      'imageIds': ordered.map((i) => int.parse(i.id)).toList(),
    }) as Map<String, dynamic>;
    return imagesFromJson(data['images']);
  }

  static Future<List<ImageItem>> addOptionImages(String serviceId, String optionId, List<XFile> files) async {
    if (isMockMode) {
      final o = _mockOption(serviceId, optionId);
      final images = [...o.images, ...await _mockImages(files)];
      _mockPutOption(serviceId, o.withImages(images));
      return images;
    }
    return imagesFromJson((await _uploadImages('/services/$serviceId/options/$optionId/images', files))['images']);
  }

  static Future<List<ImageItem>> deleteOptionImage(String serviceId, String optionId, String imageId) async {
    if (isMockMode) {
      final o = _mockOption(serviceId, optionId);
      final images = o.images.where((i) => i.id != imageId).toList();
      _mockPutOption(serviceId, o.withImages(images));
      return images;
    }
    final data = await _request('DELETE', '/services/$serviceId/options/$optionId/images/$imageId') as Map<String, dynamic>;
    return imagesFromJson(data['images']);
  }

  static Future<List<ImageItem>> reorderOptionImages(String serviceId, String optionId, List<ImageItem> ordered) async {
    if (isMockMode) {
      _mockPutOption(serviceId, _mockOption(serviceId, optionId).withImages(ordered));
      return ordered;
    }
    final data = await _request('PUT', '/services/$serviceId/options/$optionId/images/order', body: {
      'imageIds': ordered.map((i) => int.parse(i.id)).toList(),
    }) as Map<String, dynamic>;
    return imagesFromJson(data['images']);
  }

  // ── 찜 ────────────────────────────────────────
  /// 찜 켜고 끄기 (서비스·요청 공통) — 화면은 바로 바꾸고, 서버가 실패하면 되돌린다. 성공하면 true.
  /// 전에는 화면마다 따로 처리했고 API가 실패를 삼켜, 오프라인에서도 하트가 찬 채로 있다가 다음 새로고침에 말없이 꺼졌다
  static Future<bool> toggleWish(String id, {bool post = false}) async {
    final notifier = post ? wishedPostIds : wishedServiceIds;
    final was = notifier.value.contains(id);
    notifier.value = was ? ({...notifier.value}..remove(id)) : {...notifier.value, id};
    try {
      if (isMockMode) {
        await (post ? (was ? removePostWish(id) : addPostWish(id)) : (was ? removeWish(id) : addWish(id)));
      } else {
        await _request(was ? 'DELETE' : 'POST', post ? '/wishes/posts/$id' : '/wishes/$id');
      }
      return true;
    } catch (_) {
      final back = {...notifier.value};
      was ? back.add(id) : back.remove(id);
      notifier.value = back;
      return false;
    }
  }

  static Future<void> addWish(String serviceId) async {
    if (isMockMode) {
      _mockWishedServices.add(serviceId);
      return;
    }
    try {
      await _request('POST', '/wishes/$serviceId');
    } catch (_) {
      // 실패해도 UI는 이미 낙관적으로 반영됨
    }
  }

  static Future<void> removeWish(String serviceId) async {
    if (isMockMode) {
      _mockWishedServices.remove(serviceId);
      return;
    }
    try {
      await _request('DELETE', '/wishes/$serviceId');
    } catch (_) {}
  }

  static Future<void> addPostWish(String postId) async {
    if (isMockMode) {
      _mockWishedPosts.add(postId);
      return;
    }
    try {
      await _request('POST', '/wishes/posts/$postId');
    } catch (_) {}
  }

  static Future<void> removePostWish(String postId) async {
    if (isMockMode) {
      _mockWishedPosts.remove(postId);
      return;
    }
    try {
      await _request('DELETE', '/wishes/posts/$postId');
    } catch (_) {}
  }

  /// 로그인 직후 찜 상태 복원용 — wishedServiceIds에 채워 넣는다
  static Future<Set<String>> fetchMyWishServiceIds() async {
    if (isMockMode) return Set<String>.from(_mockWishedServices);
    // 실패하면 예외 — 빈 찜으로 돌려주면 홈이 하트를 모두 지웠다 (홈은 실패하면 지금 찜을 그대로 둔다)
    final list = await _request('GET', '/wishes/me') as List<dynamic>;
    return list
        .map((w) => w as Map<String, dynamic>)
        .where((w) => w['serviceId'] != null)
        .map((w) => '${w['serviceId']}')
        .toSet();
  }

  /// 로그인 직후 찜 상태 복원용 — wishedPostIds에 채워 넣는다
  static Future<Set<String>> fetchMyWishPostIds() async {
    if (isMockMode) return Set<String>.from(_mockWishedPosts);
    // 실패하면 예외 — 빈 찜으로 돌려주면 홈이 하트를 모두 지웠다 (홈은 실패하면 지금 찜을 그대로 둔다)
    final list = await _request('GET', '/wishes/me') as List<dynamic>;
    return list
        .map((w) => w as Map<String, dynamic>)
        .where((w) => w['postId'] != null)
        .map((w) => '${w['postId']}')
        .toSet();
  }

  // ── 채팅 ──────────────────────────────────────
  static bool _demoRoomsSeeded = false;

  /// 실서버는 사장님이 견적을 보내면 채팅방이 생긴다(시드한 demo-guest-1도 방 2개).
  /// Mock 데모 계정도 같은 모습이 되게, 내 요청에 온 제안마다 수락 전 방을 한 번 만들어 둔다.
  static void _seedDemoQuoteRooms() {
    if (_demoRoomsSeeded || !_isMockDemo) return;
    _demoRoomsSeeded = true;
    for (final post in _mockPosts.where((p) => p.userId == 1 && p.isOpen)) {
      for (final bid in post.bids.reversed) {
        mockAddQuoteRoom(post, bid);
      }
    }
  }

  /// Mock: 사장님 제안이 오면 실서버처럼 그 사장님과의 수락 전 채팅방을 만든다 (이미 있으면 그대로)
  static void mockAddQuoteRoom(PostData post, BidItem bid) {
    if (_mockChatRooms.any((r) => r.quoteId == bid.id)) return;
    _mockChatRooms.insert(0, ChatRoom(
      id: 'mock-room-${bid.id}',
      postId: post.id,
      postTitle: post.title,
      hostName: bid.hostName,
      hostType: '${post.catEmoji} ${post.cat}', // 실서버 방과 같은 표기
      lastMessage: bid.message,
      time: bid.time,
      color: bid.color,
      icon: Icons.storefront_rounded,
      isOnline: false,
      quotePrice: bid.price,
      quotePeriod: post.schedule,
      quotePeople: post.count,
      quoteDescription: bid.message,
      quoteId: bid.id,
      quoteStatus: 'PENDING',
    ));
  }

  /// 채팅방은 사장님이 견적을 보낼 때 서버가 만든다(QuoteService). 여기서는 만들지 않고 조회만 한다.
  /// 이미 존재하는 채팅방 목록만 조회한다.
  static Future<List<ChatRoom>> fetchChatRooms() async {
    if (isMockMode) {
      _seedDemoQuoteRooms();
      return List<ChatRoom>.unmodifiable(_mockChatRooms);
    }
    final list = await _request('GET', '/chatrooms') as List<dynamic>;
    // 서버는 오래된 방부터 준다 — 새로 생긴 방(새 제안)이 목록 맨 아래에 붙어 "안 왔다"처럼 보였다 → 새 방부터
    return await Future.wait(newestById(list.cast<Map<String, dynamic>>(), 'chatroomId').map(_toChatRoom));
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
      postId: m['postId'] == null ? null : '${m['postId']}',
      postTitle: m['postTitle'] as String?,
      hostName: otherName,
      hostType: '${_catEmoji(category)} ${_catLabel(category)}',
      // 메시지가 아직 없으면 왜 생긴 방인지 — 제안 금액을 보여주면 손님이 목록에서 바로 비교할 수 있다
      lastMessage: last != null
          ? last['content'] as String
          : matchedQuote?['price'] is int
              ? (isHost ? '보낸 견적 ₩${_formatWon(matchedQuote!['price'] as int)}' : '제안 도착 ₩${_formatWon(matchedQuote!['price'] as int)}')
              : '채팅방이 생성됐어요',
      time: last != null ? _relativeTime(last['createdAt'] as String) : _relativeTime(m['createdAt'] as String),
      color: style.$1,
      icon: style.$3,
      isOnline: false,
      isGuest: !isHost,
      quotePrice: matchedQuote != null ? '₩${_formatWon(matchedQuote['price'] as int)}' : null,
      quotePeriod: (startDate != null && endDate != null) ? reservationPeriod(startDate, endDate) : null,
      quotePeople: headcount != null ? '$headcount명' : null,
      quoteDeadline: null, // 백엔드에 견적 유효기간 개념 없음
      quoteDescription: matchedQuote?['description'] as String?,
      quoteId: matchedQuote != null ? '${matchedQuote['quoteId']}' : null,
      quoteStatus: matchedQuote != null ? matchedQuote['status'] as String? : null,
    );
  }

  static Future<List<Map<String, dynamic>>> fetchMessages(String chatroomId) async {
    if (isMockMode) return List.of(_mockMessages[chatroomId] ?? const []);
    final list = await _request('GET', '/chatrooms/$chatroomId/messages') as List<dynamic>;
    final myId = UserSession.instance.userId;
    return list.map((m) {
      final mm = m as Map<String, dynamic>;
      return <String, dynamic>{
        'isMe': myId != null && myId == (mm['senderId'] as int),
        'text': mm['content'] as String,
        'time': _formatTimeOfDay(mm['createdAt'] as String),
        'date': (mm['createdAt'] as String).substring(0, 10),
      };
    }).toList();
  }

  static Future<void> sendMessage(String roomId, String text) async {
    if (isMockMode) {
      (_mockMessages[roomId] ??= []).add({'isMe': true, 'text': text, 'time': '방금'});
      return;
    }
    await _request('POST', '/chatrooms/$roomId/messages', body: {'content': text});
  }

  // ── 예약 ──────────────────────────────────────
  /// 예약 생성 — 새 reservationId 반환 (결제 단계로 이어감). 실패하면 ApiException
  static Future<String> createReservation({
    required String optionId,
    required DateTime startDate,
    required DateTime endDate,
    required int headcount,
  }) async =>
      (await createReservationWithPrice(optionId: optionId, startDate: startDate, endDate: endDate, headcount: headcount)).id;

  /// 예약 생성 + 서버가 정한 결제 금액. 결제 화면은 이 금액을 쓴다 — 서버가 결제 준비(prepare)에서 같은 금액을 확인한다
  /// (박수·인원에 따라 총액이 달라질 수 있어 앱이 따로 계산한 값을 믿지 않는다). 응답에 금액이 없으면 price는 null
  static Future<({String id, int? price})> createReservationWithPrice({
    required String optionId,
    required DateTime startDate,
    required DateTime endDate,
    required int headcount,
  }) async {
    if (isMockMode) {
      await Future.delayed(const Duration(milliseconds: 400));
      ServiceItem? svc;
      ServiceOptionData? opt;
      for (final s in _mockServices) {
        for (final o in s.options) {
          if (o.id == optionId) {
            svc = s;
            opt = o;
          }
        }
      }
      final id = 'mock-res-${_mockReservations.length + 1}';
      final price = (svc == null || opt == null) ? 0 : estimateBookingTotal(svc.category, opt.price, opt.capacity, headcount, startDate, endDate);
      _mockReservations.insert(0, {
        'reservationId': id,
        'optionName': svc == null ? '예약' : '${svc.title} · ${opt!.name}',
        'startDate': _isoDate(startDate),
        'endDate': _isoDate(endDate),
        'headcount': headcount,
        'price': price,
        'reservationStatus': 'PENDING',
        'paymentStatus': 'PENDING',
        // 실서버 예약 응답처럼 사장님 정보 — 예약 카드의 사장님 이름·리뷰 카드의 업체 이름에 쓰인다
        'hostId': svc?.hostId ?? 0,
        if (svc != null) 'hostName': svc.hostName,
        if (svc != null) 'serviceTitle': svc.title,
      });
      return (id: id, price: price);
    }
    final data = await _request('POST', '/reservations', body: {
      'optionId': int.parse(optionId),
      'startDate': _isoDate(startDate),
      'endDate': _isoDate(endDate),
      'headcount': headcount,
    }) as Map<String, dynamic>;
    return (id: '${data['reservationId']}', price: (data['price'] as num?)?.toInt());
  }

  // ── 결제 ──────────────────────────────────────
  // 명세: docs/payment_api.md — 흐름: prepare → (PG 결제창) → confirm

  /// 1단계: 결제 준비 — 서버가 주문번호를 만들고 금액을 확정한다
  static Future<PaymentPrepare> preparePayment({
    required String reservationId,
    required PayMethod method,
    required int amount,
    String? cardCompany,
    int installment = 0,
  }) async {
    if (isMockMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return PaymentPrepare(
        // 시연 화면에 'mock-pay-…'가 보이지 않게 실제 주문번호처럼 (SH날짜-6자리)
        paymentId: 'SH${DateTime.now().toIso8601String().substring(0, 10).replaceAll('-', '')}-${(DateTime.now().millisecondsSinceEpoch % 1000000).toString().padLeft(6, '0')}',
        amount: amount,
        orderName: 'SPACE HUB 예약',
      );
    }
    try {
      final d = await _request('POST', '/payments/prepare', body: {
        'reservationId': int.tryParse(reservationId) ?? reservationId,
        'method': method.code,
        'amount': amount,
        'cardCompany': ?cardCompany,
        if (method == PayMethod.card) 'installment': installment,
      }) as Map<String, dynamic>;
      return PaymentPrepare(
        paymentId: '${d['paymentId']}',
        amount: (d['amount'] as num).toInt(),
        orderName: d['orderName'] as String? ?? 'SPACE HUB 예약',
        pgProvider: d['pgProvider'] as String?,
        clientKey: d['clientKey'] as String?,
        customerKey: d['customerKey'] as String?,
      );
    } on ApiException catch (e) {
      throw PaymentException(e.message);
    }
  }

  /// 3단계: 결제 승인 — PG 인증 결과를 서버에 넘겨 최종 승인 + 예약 확정
  static Future<PaymentReceipt> confirmPayment({
    required String reservationId,
    required PaymentPrepare prepare,
    required PayMethod method,
    String? paymentKey,
    String? methodDetail,
  }) async {
    if (isMockMode) {
      await Future.delayed(const Duration(milliseconds: 500));
      for (final r in _mockReservations) {
        if (r['reservationId'] == reservationId) {
          r['paymentStatus'] = 'PAID';
          r['reservationStatus'] = 'CONFIRMED';
        }
      }
      return PaymentReceipt(
        paymentId: prepare.paymentId,
        reservationId: reservationId,
        method: method,
        methodDetail: methodDetail,
        amount: prepare.amount,
        approvedAt: clock.now(),
      );
    }
    try {
      final d = await _request('POST', '/payments/confirm', body: {
        'paymentId': prepare.paymentId,
        'paymentKey': ?paymentKey,
        'amount': prepare.amount,
      }) as Map<String, dynamic>;
      return PaymentReceipt(
        paymentId: '${d['paymentId']}',
        reservationId: '${d['reservationId'] ?? reservationId}',
        method: PayMethod.fromCode(d['method'] as String?) ?? method,
        methodDetail: d['methodDetail'] as String? ?? methodDetail,
        amount: (d['amount'] as num?)?.toInt() ?? prepare.amount,
        approvedAt: DateTime.tryParse(d['approvedAt'] as String? ?? '') ?? clock.now(),
        receiptUrl: d['receiptUrl'] as String?,
      );
    } on ApiException catch (e) {
      throw PaymentException(e.message);
    }
  }

  static Future<List<Map<String, dynamic>>> fetchMyReservations() async {
    if (isMockMode) return _mockReservations.map((r) => Map<String, dynamic>.from(r)).toList();
    final list = await _request('GET', '/reservations/me') as List<dynamic>;
    return newestById(list.cast<Map<String, dynamic>>(), 'reservationId').map((r) {
      // 바로 예약은 서버 optionName이 옵션 이름뿐("독채 전체")이라 어느 가게인지 안 보였다 — 서비스 이름을 앞에 붙인다(Mock과 같게).
      // 견적 수락 예약은 서버가 둘 다 요청 제목으로 주므로 그대로
      final service = r['serviceTitle'] as String?;
      final option = r['optionName'] as String?;
      if (r['quoteId'] == null && service != null && service.isNotEmpty && option != null && !option.startsWith(service)) {
        return {...r, 'optionName': '$service · $option'};
      }
      return r;
    }).toList();
  }

  /// 게스트가 취소할 때의 환불 규정 — 백엔드 기본 규정과 같다 (Mock 모드 전용)
  static int _mockRefundPercent(int daysBefore) => daysBefore >= 7 ? 100 : daysBefore >= 3 ? 70 : daysBefore >= 1 ? 50 : 0;

  /// 취소하면 얼마를 돌려받는지 미리 본다
  static Future<RefundPreview> fetchRefundPreview(String reservationId) async {
    if (isMockMode) {
      final r = [..._mockReservations, ..._mockHostReservations].firstWhere((e) => e['reservationId'] == reservationId, orElse: () => throw ApiException('예약을 찾을 수 없어요'));
      if (r['reservationStatus'] == 'CANCELLED') return const RefundPreview(cancellable: false, reason: '이미 취소된 예약이에요.');
      final now = clock.now();
      final days = DateTime.parse(r['startDate'] as String).difference(DateTime(now.year, now.month, now.day)).inDays;
      if (days < 0) return const RefundPreview(cancellable: false, reason: '이용이 시작된 예약은 취소할 수 없어요.');
      if (r['paymentStatus'] != 'PAID') return RefundPreview(cancellable: true, daysBeforeStart: days);
      final paid = r['price'] as int;
      final percent = _mockRefundPercent(days);
      return RefundPreview(cancellable: true, paid: true, paidAmount: paid, refundPercent: percent, refundAmount: paid * percent ~/ 100, daysBeforeStart: days);
    }
    return refundPreviewFromJson(await _request('GET', '/reservations/$reservationId/refund-preview') as Map<String, dynamic>);
  }

  static RefundPreview refundPreviewFromJson(Map<String, dynamic> m) => RefundPreview(
    cancellable: m['cancellable'] as bool? ?? false,
    reason: m['reason'] as String?,
    paid: m['paid'] as bool? ?? false,
    paidAmount: m['paidAmount'] as int? ?? 0,
    refundPercent: m['refundPercent'] as int? ?? 0,
    refundAmount: m['refundAmount'] as int? ?? 0,
    daysBeforeStart: (m['daysBeforeStart'] as num?)?.toInt(),
    cancelledByHost: m['cancelledByHost'] as bool? ?? false,
  );

  static Future<void> cancelReservation(String reservationId, {String? reason}) async {
    if (isMockMode) {
      final preview = await fetchRefundPreview(reservationId);
      if (!preview.cancellable) throw ApiException(preview.reason ?? '취소할 수 없는 예약이에요.');
      final r = [..._mockReservations, ..._mockHostReservations].firstWhere((e) => e['reservationId'] == reservationId);
      r['reservationStatus'] = 'CANCELLED';
      if (preview.paid && preview.refundAmount > 0) {
        r['refundAmount'] = preview.refundAmount;
        r['paymentStatus'] = preview.refundPercent == 100 ? 'REFUNDED' : 'PARTIAL_REFUNDED';
      }
      return;
    }
    await _request('PATCH', '/reservations/$reservationId/cancel', body: {
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
  }

  /// 내(호스트)가 받은 예약 요청 목록
  static Future<List<Map<String, dynamic>>> fetchHostReservations() async {
    if (isMockMode) return (_isMockDemo ? _mockHostReservations : const <Map<String, dynamic>>[]).map((r) => Map<String, dynamic>.from(r)).toList();
    final list = await _request('GET', '/reservations/host/me') as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  static Future<bool> confirmReservation(String reservationId) async {
    if (isMockMode) {
      _mockHostReservations.firstWhere((r) => r['reservationId'] == reservationId)['reservationStatus'] = 'CONFIRMED';
      return true;
    }
    await _request('PATCH', '/reservations/$reservationId/confirm');
    return true;
  }

  // ── 리뷰 ──────────────────────────────────────
  /// 호스트는 예약에서 서버가 파생하므로 클라이언트가 별도로 지정하지 않음
  static Future<bool> createReview({
    required String reservationId,
    required int rating,
    required String content,
  }) async {
    if (isMockMode) {
      final r = [..._mockReservations, ..._mockHostReservations].firstWhere((e) => e['reservationId'] == reservationId, orElse: () => const {});
      _mockReviews.insert(0, {'reservationId': reservationId, 'hostName': r['hostName'] ?? '사장님', 'serviceTitle': r['serviceTitle'], 'rating': rating, 'content': content, 'createdAt': DateTime.now().toIso8601String()});
      return true;
    }
    await _request('POST', '/reviews', body: {
      'reservationId': int.parse(reservationId),
      'rating': rating,
      'content': content,
    });
    return true;
  }

  static final List<Map<String, dynamic>> _mockReviews = []; // Mock 모드에서 쓴 리뷰

  /// 한 서비스의 최신 리뷰 — 서비스 상세를 열 때 다시 불러온다.
  /// (목록은 홈에서 한 번 불러 둔 것이라, 방금 쓴 리뷰가 상세에 안 보였다 — 팀 테스트 11/11). 실패하면 null
  static Future<List<ReviewItem>?> fetchServiceReviews(String serviceId) async {
    if (isMockMode) return null;
    try {
      final list = await _request('GET', '/reviews/service/$serviceId') as List<dynamic>;
      return list.map((r) => reviewFromJson(r as Map<String, dynamic>)).toList();
    } catch (_) {
      return null;
    }
  }

  static Future<List<Map<String, dynamic>>> fetchMyReviews() async {
    if (isMockMode) return List.of(_mockReviews);
    final list = await _request('GET', '/reviews/me') as List<dynamic>;
    return newestById(list.cast<Map<String, dynamic>>(), 'reviewId');
  }

  /// 호스트인 내가 받은 리뷰 전체 — (리뷰, 서비스 이름). 견적 수락 예약의 리뷰는 서비스 이름이 없다
  static Future<List<(ReviewItem, String?)>> fetchReceivedReviews() async {
    if (isMockMode) {
      return [for (final s in _mockMyServices) for (final r in s.reviews) (r, s.title)];
    }
    final list = await _request('GET', '/reviews/host/${UserSession.instance.userId}') as List<dynamic>;
    return list.map((r) {
      final m = r as Map<String, dynamic>;
      return (reviewFromJson(m), m['serviceTitle'] as String?);
    }).toList();
  }

  /// 카테고리 평균 시세 — 집계할 옵션이 없으면 null
  static Future<PriceStats?> fetchPriceStats(String categoryLabel) async {
    if (isMockMode) return statsFromServices(categoryLabel, _mockServices);
    final m = await _request('GET', '/stats/prices?category=${_categoryToBackend[categoryLabel] ?? 'PARTY_ROOM'}') as Map<String, dynamic>;
    if ((m['count'] as num? ?? 0) == 0 || m['avg'] == null) return null;
    return PriceStats(m['min'] as int, m['max'] as int, m['avg'] as int, m['unitLabel'] as String? ?? '');
  }

  /// Mock 모드: 새 요청글·도착한 제안을 Mock 저장소에도 반영한다
  static void mockPutPost(PostData post) {
    final i = _mockPosts.indexWhere((p) => p.id == post.id);
    if (i >= 0) {
      _mockPosts[i] = post;
    } else {
      _mockPosts.insert(0, post);
    }
  }

  /// 요청글 수정 폼을 채울 원본 값
  static Future<PostEditData> fetchPostForEdit(String postId) async {
    if (isMockMode) {
      final p = _mockPosts.firstWhere((e) => e.id == postId, orElse: () => throw ApiException('요청글을 찾을 수 없어요'));
      final dates = RegExp(r'\d{4}\.\d{2}\.\d{2}').allMatches(p.schedule ?? '').map((m) => DateTime.parse(m.group(0)!.replaceAll('.', '-'))).toList();
      return PostEditData(startDate: dates.firstOrNull, endDate: dates.lastOrNull, title: p.title, content: p.detail, region: p.loc, headcount: _digits(p.count), budget: _digits(p.budget) * 10000);
    }
    return postEditFromJson(await _request('GET', '/posts/$postId') as Map<String, dynamic>);
  }

  static PostEditData postEditFromJson(Map<String, dynamic> m) => PostEditData(
    title: m['title'] as String,
    content: m['content'] as String? ?? '',
    region: m['region'] as String? ?? '',
    startDate: DateTime.tryParse(m['startDate'] as String? ?? ''),
    endDate: DateTime.tryParse(m['endDate'] as String? ?? ''),
    headcount: m['headcount'] as int?,
    budget: m['budget'] as int?,
    category: m['category'] as String?,
  );

  /// 요청글 수정 — 서버는 모든 값을 새 값으로 바꾼다. 모집 중인 글만 수정할 수 있다
  static Future<void> updatePost(String postId, PostEditData d) async {
    if (isMockMode) {
      final i = _mockPosts.indexWhere((p) => p.id == postId);
      if (i >= 0) {
        _mockPosts[i] = _mockPosts[i].copyWith(title: d.title, detail: d.content, loc: d.region, count: '${d.headcount}명', budget: '${(d.budget ?? 0) ~/ 10000}만원');
      }
      return;
    }
    await _request('PATCH', '/posts/$postId', body: {
      'title': d.title,
      'content': d.content,
      'region': d.region,
      'startDate': d.startDate == null ? null : _isoDate(d.startDate!),
      'endDate': d.endDate == null ? null : _isoDate(d.endDate!),
      'headcount': d.headcount,
      'budget': d.budget,
      'category': d.category,
    });
  }

  /// 내 요청글 마감 — 더 이상 제안을 받지 않는다
  static Future<void> closePost(String postId) async {
    if (isMockMode) {
      final i = _mockPosts.indexWhere((p) => p.id == postId);
      if (i >= 0) _mockPosts[i] = _mockPosts[i].copyWith(status: 'CLOSED');
      return;
    }
    await _request('PATCH', '/posts/$postId/close');
  }

  // ── 계정 설정 ──────────────────────────────────
  static Future<void> changePassword({required String currentPassword, required String newPassword}) async {
    if (isMockMode) return;
    final data = await _request('PATCH', '/users/me/password', body: {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    });
    // 비밀번호를 바꾸면 이전 토큰이 모두 폐기되므로, 응답으로 받은 새 토큰으로 바꿔 둔다
    if (data is Map<String, dynamic> && data['token'] != null) {
      _applyTokens(data);
    }
  }

  // ── 알림 세부 설정 (로컬 저장) — 서버는 전체 on/off 하나만 지원 ──
  static const notiKeys = ['quote', 'chat', 'review', 'marketing', 'system'];
  static const notiDefaults = {'quote': true, 'chat': true, 'review': true, 'marketing': false, 'system': true};

  static Future<Map<String, bool>> loadNotiPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final map = {for (final k in notiKeys) k: prefs.getBool('noti_$k') ?? notiDefaults[k]!};
    mutedNotiTypes
      ..clear()
      ..addAll(map.entries.where((e) => !e.value && e.key != 'marketing').map((e) => e.key));
    return map;
  }

  static Future<void> saveNotiPrefs(Map<String, bool> map) async {
    final prefs = await SharedPreferences.getInstance();
    for (final e in map.entries) {
      await prefs.setBool('noti_${e.key}', e.value);
    }
    await loadNotiPrefs();
  }

  static Future<bool> fetchNotificationsEnabled() async {
    if (isMockMode) return true;
    final data = await _request('GET', '/users/me') as Map<String, dynamic>;
    return data['notificationsEnabled'] as bool? ?? true;
  }

  static Future<void> updateNotificationsEnabled(bool enabled) async {
    if (isMockMode) return;
    await _request('PATCH', '/users/me/notification-setting', body: {'enabled': enabled});
  }

  // ── 키워드 알림 ─────────────────────────────────
  // 등록한 키워드가 들어간 새 견적 요청글이 올라오면 KEYWORD_POST_MATCHED 알림이 온다 (최대 10개, 2~30자)
  static final _mockKeywords = <KeywordAlertItem>[];

  static Future<List<KeywordAlertItem>> fetchKeywordAlerts() async {
    if (isMockMode) return List.of(_mockKeywords);
    final list = await _request('GET', '/keyword-alerts') as List<dynamic>;
    return list.map((e) {
      final m = e as Map<String, dynamic>;
      return KeywordAlertItem(id: '${m['alertId']}', keyword: m['keyword'] as String);
    }).toList();
  }

  /// 실패하면 ApiException — 서버 메시지(중복, 개수 초과, 너무 짧음)를 그대로 보여주면 된다
  static Future<KeywordAlertItem> addKeywordAlert(String keyword) async {
    if (isMockMode) {
      final item = KeywordAlertItem(id: 'mock-kw-${DateTime.now().millisecondsSinceEpoch}', keyword: keyword.trim());
      _mockKeywords.insert(0, item);
      return item;
    }
    final m = await _request('POST', '/keyword-alerts', body: {'keyword': keyword}) as Map<String, dynamic>;
    return KeywordAlertItem(id: '${m['alertId']}', keyword: m['keyword'] as String);
  }

  static Future<void> deleteKeywordAlert(String id) async {
    if (isMockMode) {
      _mockKeywords.removeWhere((k) => k.id == id);
      return;
    }
    await _request('DELETE', '/keyword-alerts/$id');
  }

}
