import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../widgets/common.dart';
import '../widgets/confetti.dart';
import '../core/korean_text.dart';
import '../widgets/notif_banner.dart';
import '../widgets/nudge_hosts_sheet.dart';
import '../services/app_mode.dart';
import 'main_page.dart';
import 'search_page.dart';
import 'ai_pick_page.dart';
import 'chat_page.dart';
import 'my_page.dart';
import 'needs_form_page.dart';
import 'post_detail_page.dart';
import 'service_detail_page.dart';
import '../models/reverse_data.dart';

/// Mock 제안이 도착하는 시각(초) — 테스트가 "제안 기다리는 화면"을 보려면 늦출 수 있다
@visibleForTesting
List<int> debugMockBidDelays = const [4, 9, 16];

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentIndex = 0;
  final String _searchCategory = '전체';
  final String _searchQuery = '';
  // ✅ 채팅 unread — ChatPage가 실제 채팅방 조회 후 onUnreadChanged로 갱신
  int _chatUnread = 0;
  String? _chatInitialHost; // ✅ 서비스 상세 → 채팅방 자동 오픈용
  String? _chatInitialPost; // 요청글에서 들어오면 그 글의 채팅방을 연다
  int _myPageRefreshTick = 0; // ✅ 마이 탭 진입 시마다 증가 → 예약/견적 등을 최신 상태로 재조회

  // ✅ 탭별 ScrollController — 더블탭 시 스크롤 top
  final Map<int, ScrollController> _scrollControllers = {
    0: ScrollController(), // 홈
    1: ScrollController(), // 탐색
    3: ScrollController(), // 채팅
    4: ScrollController(), // 마이페이지
  };

  void _onTabTapped(int index) {
    if (index != 4) _mySubReturnTab = null; // 다른 탭으로 직접 옮기면 되돌아갈 곳도 잊는다
    if (_currentIndex == index) {
      // ✅ 같은 탭 클릭 → 스크롤 맨 위로
      final ctrl = _scrollControllers[index];
      if (ctrl != null && ctrl.hasClients) {
        ctrl.animateTo(0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
      return;
    }
    setState(() {
      _currentIndex = index;
      // ✅ 즉시예약 등 다른 화면에서 예약을 완료하고 마이 탭으로 돌아올 때
      // MyPage가 AutomaticKeepAliveClientMixin으로 살아있어 initState가 다시 안 불리는 문제 보완
      if (index == 4) _myPageRefreshTick++;
    });
    if (index == 3) _chatPageKey.currentState?.refreshRooms(); // 새 제안으로 생긴 방이 바로 보이게
    if (index == 0 || index == 1) _searchPageKey.currentState?.refreshOnVisit(); // 새 손님 요청·도착한 제안이 보이게
  }

  // ✅ 채팅 탭 이동 — 실제 채팅방은 호스트가 게시글에 견적을 제출하는 순간 백엔드가 자동 생성하므로
  // 여기서 로컬로 채팅방을 만들지 않는다. 없으면 안내만 하고 이동하지 않음.
  Future<void> _navigateToChat(String hostName, {String? postId}) async {
    bool isTarget(ChatRoom r) => r.hostName == hostName && (postId == null || r.postId == postId);
    var exists = kChatRooms.any(isTarget);
    if (!exists) {
      // ✅ 캐시가 오래됐을 수 있음 (예: 방금 견적이 도착해 채팅방이 막 생성된 직후) — 한 번 더 확인
      try {
        final rooms = await ApiService.fetchChatRooms();
        kChatRooms
          ..clear()
          ..addAll(rooms);
        exists = kChatRooms.any(isTarget);
      } catch (_) {}
    }
    if (!exists) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('채팅은 사장님이 제안을 보내면 열려요. 제안이 도착하면 자동으로 채팅방이 생겨요!'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: Duration(seconds: 3),
      ));
      return;
    }
    setState(() {
      _chatInitialHost = hostName;
      _chatInitialPost = postId;
      _currentIndex = 3;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() { _chatInitialHost = null; _chatInitialPost = null; });
    });
  }

  // ✅ 새 견적 추가 대기 목록 — MyPage 탭 진입 시 반영
  Map<String, String>? _pendingNewQuote;
  String? _pendingMyPageSubPage; // ✅ 마이페이지 특정 서브페이지로 이동 요청

  // 다른 탭에서 마이의 하위 화면을 열었을 때 그 화면의 뒤로가 돌아갈 탭 (홈 "결제하기" → 예약 내역 → 뒤로 = 홈, 팀 테스트 11/11)
  int? _mySubReturnTab;

  /// 다른 탭에서 마이페이지의 특정 화면(예: 예약 내역)으로 바로 이동
  void _openMySubPage(String sub) {
    setState(() {
      _mySubReturnTab = _currentIndex == 4 ? null : _currentIndex;
      _pendingMyPageSubPage = sub;
      _onTabTapped(4);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _pendingMyPageSubPage = null);
    });
  }

  // ✅ 알림 탭 → 관련 화면으로 이동 (알림 목록·상단 배너 공용)
  // targetType: POST | RESERVATION | CHAT_ROOM | SERVICE — 이동 대상이 없거나 모르는 값이면 아무것도 하지 않고 false
  // true를 돌려주면 탭이 바뀐 것(채팅·마이) — 알림 목록은 닫아도 된다
  Future<bool> _openNotifTarget(NotifItem n) async {
    final id = n.targetId;
    // AI 픽·관심 알림은 서버가 이동 대상을 주지 않는다(backend_todo). "매칭을 시작해보세요"를 눌렀는데
    // 아무 일도 없으면 사장님이 할 일이 없으니, 내 서비스에 맞는 요청 보드로 보낸다
    if (id == null && (n.kind == 'AI_PICK_REQUEST' || n.kind == 'HOST_INTEREST_RECEIVED')) {
      _onTabTapped(1);
      _searchPageKey.currentState?.updateCategory('전체', mode: 'posts', hostMatch: true);
      return true;
    }
    if (id == null) return false;
    try {
      switch (n.targetType) {
        case 'POST':
          final post = await _findOrRefresh(kPosts, (p) => p.id == id, ApiService.fetchPosts);
          if (post == null) return _notFound('요청글');
          _pushPost(post);
          return false;
        case 'SERVICE':
          final service = await _findOrRefresh(kServices, (s) => s.id == id, ApiService.fetchServices);
          if (service == null) return _notFound('서비스');
          _pushService(service, isOwnerView: n.kind == 'REVIEW_RECEIVED'); // 리뷰 알림은 호스트 본인 서비스
          return false;
        case 'CHAT_ROOM':
          final room = await _findOrRefresh(kChatRooms, (r) => r.id == id, ApiService.fetchChatRooms);
          if (room == null) return _notFound('채팅방');
          await _navigateToChat(room.hostName, postId: room.postId);
          return true;
        case 'RESERVATION':
          // 손님이 한 예약이면 예약 내역, 아니면 사장님의 받은 예약. 지금 확정 알림은 사장님에게만 가지만
          // 손님 확정 알림이 생겨도(backend_todo) 맞게 가도록 종류와 상관없이 내 예약에 있는지로 구분한다
          var sub = 'hostReservations';
          final mine = await ApiService.fetchMyReservations();
          if (mine.any((r) => '${r['reservationId']}' == id)) sub = 'reservations';
          if (!mounted) return false;
          _openMySubPage(sub);
          return true;
        default:
          return false;
      }
    } catch (_) {
      return _showNotifError('불러오지 못했어요. 네트워크 상태를 확인하고 다시 눌러주세요.');
    }
  }

  /// 캐시에서 찾고, 없으면 서버에서 다시 받아 찾는다.
  /// 캐시는 받아오기에 성공했을 때만 바꾼다 — 먼저 비우면 실패 시 홈 목록까지 사라진다.
  /// 빈 결과로는 덮어쓰지 않는다.
  Future<T?> _findOrRefresh<T>(List<T> cache, bool Function(T) match, Future<List<T>> Function() fetch) async {
    final cached = cache.where(match).firstOrNull;
    if (cached != null) return cached;
    final fresh = await fetch();
    if (fresh.isNotEmpty) {
      cache
        ..clear()
        ..addAll(fresh);
    }
    return fresh.where(match).firstOrNull;
  }

  bool _notFound(String what) => _showNotifError('${withObjectParticle(what)} 찾을 수 없어요. 삭제됐거나 마감됐을 수 있어요.');

  bool _showNotifError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: const Duration(seconds: 2),
      ));
    }
    return false;
  }

  void _pushPost(PostData post) {
    if (!mounted) return;
    Navigator.of(context).push(SlideRoute(
      page: PostDetailPage(
        post: post,
        onBack: () => Navigator.of(context).pop(),
        onNavigateToQuote: () {
          Navigator.of(context).pop();
          _openNeeds(post.cat);
        },
        onNavigateToChat: (hostName, {postId}) {
          Navigator.of(context).pop();
          _navigateToChat(hostName, postId: postId);
        },
      ),
    ));
  }

  void _pushService(ServiceItem service, {bool isOwnerView = false}) {
    if (!mounted) return;
    Navigator.of(context).push(SlideRoute(
      page: ServiceDetailPage(
        item: service,
        isOwnerView: isOwnerView,
        onBack: () => Navigator.of(context).pop(),
        onRequestQuote: () {
          Navigator.of(context).pop();
          _openNeeds(service.category);
        },
        onNavigateToChat: (hostName, {postId}) {
          Navigator.of(context).pop();
          _navigateToChat(hostName, postId: postId);
        },
      ),
    ));
  }

  // ✅ 조건 올리기 — 카테고리를 먼저 정하고(없으면 선택 시트), 카테고리별 조건 화면으로 이동
  Future<void> _openNeeds(String? category, {Map<String, dynamic>? prefill}) async {
    final cat = category ?? await showCategoryPickerSheet(context);
    if (cat == null || !mounted) return;
    _aiPickSentForForm = ((prefill?['_aiPickSent'] as List?) ?? const []).whereType<String>().toList();
    _aiPickCountForForm = (prefill?['_aiPickCount'] as int?) ?? _aiPickSentForForm.length;
    Navigator.of(context).push(
      SlideRoute(
        page: NeedsFormPage(
          category: cat,
          prefill: prefill,
          onSuccess: _onRequestCreated,
        ),
      ),
    );
  }

  void _pushQuotePage() => _openNeeds(null);

  /// AI 픽에서 알림을 보낸 뒤 "요청도 올려서" 연 요청서면, 그때 알린 서비스 — 올라간 요청에 '이미 보냄'으로 붙인다
  List<String> _aiPickSentForForm = const [];
  /// 그중 서버가 실제로 알린 곳 수 — 알림을 끈 사장님은 빠져서 위 목록보다 작을 수 있다
  int _aiPickCountForForm = 0;

  // ✅ 요청이 올라간 직후 — 게시글/내 견적/알림에 반영하고 탐색 > 내 요청으로 이동
  void _onRequestCreated(Map<String, String> q) {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final catName = q['catName'] ?? '펜션';
    final meta = catMeta(catName);
    final budgetWon = int.tryParse(q['budget'] ?? '') ?? 0;
    final today = clock.now().toString().substring(0, 10).replaceAll('-', '.');
    final post = PostData(
      id: q['postId'] ?? 'post_new_$stamp',
      title: q['title'] ?? '$catName 제안 요청',
      cat: catName,
      catEmoji: meta.emoji,
      loc: q['region'] ?? '청주',
      count: '${q['headcount'] ?? '-'}명',
      budget: budgetWon > 0 ? '${budgetWon ~/ 10000}만원' : '제한 없음',
      bidCount: 0,
      authorName: UserSession.instance.name,
      authorBadge: '손님',
      detail: q['detail'] ?? '',
      // 이용일 = 고른 일정의 첫날 (서버도 startDate로 채운다). 전에는 "오늘+7일"이라 상세 머리에 고른 날과 다른 이용일·D-day가 나왔다
      deadline: RegExp(r'\d{4}\.\d{2}\.\d{2}').firstMatch(q['schedule'] ?? '')?.group(0)
          ?? clock.now().add(const Duration(days: 7)).toString().substring(0, 10).replaceAll('-', '.'),
      schedule: q['schedule'],
      tags: (q['tags'] ?? '').split(',').where((t) => t.isNotEmpty).toList(),
      bids: <BidItem>[],
      userId: UserSession.instance.userId,
    );
    kPosts.insert(0, post);
    if (ApiService.isMockMode) ApiService.mockPutPost(post);
    if (_aiPickSentForForm.isNotEmpty) {
      nudgedServices.value = {...nudgedServices.value, post.id: {...nudgedFor(post.id), ..._aiPickSentForForm}};
    }
    final aiPickAlerted = _aiPickCountForForm;
    _aiPickSentForForm = const [];
    _aiPickCountForForm = 0;
    kMyQuotes.insert(0, {
      'postId': post.id,
      'title': post.title,
      'cat': catName,
      'date': today,
      'status': '모집중',
      'bids': '0',
      'budget': post.budget, // 서버에서 받은 내 요청 목록과 같은 '100만원' 형식
    });
    if (ApiService.isMockMode) {
      kNotifs.insert(0, NotifItem(
        id: 'notif_new_$stamp',
        type: 'quote',
        title: '요청이 올라갔어요!',
        body: '${post.title} — 사장님들께 알림을 보냈어요. 제안이 오면 알려드릴게요.',
        time: '방금',
        isRead: false,
      ));
    }
    postsRevision.value++;
    _onTabTapped(1);
    _searchPageKey.currentState?.showMine();
    if (ApiService.isMockMode) _simulateBids(post);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showRequestSent(post, aiPickAlerted: aiPickAlerted);
    });
  }

  /// 요청을 올린 순간 — 전에는 3초짜리 스낵바뿐이라 이 앱의 첫 "보냈다" 순간이 그냥 지나갔다.
  /// 색종이와 함께 누구에게 알렸는지(같은 카테고리 사장님 사진·수)와 다음에 무슨 일이 생기는지를 보여 준다
  void _showRequestSent(PostData post, {int aiPickAlerted = 0}) {
    final hosts = <String, String?>{};
    for (final s in kServices.where((s) => s.category == post.cat && !(UserSession.instance.userId != null && s.hostId == UserSession.instance.userId))) {
      hosts.putIfAbsent(s.hostName, () => s.imageUrl);
    }
    // 사진 없는 곳(실서버 시드 대부분, imageUrl ''/null)은 깨진 사진 동그라미가 되므로 뺀다
    final photos = hosts.values.whereType<String>().where((u) => u.trim().isNotEmpty).take(4).toList();
    final meta = catMeta(post.cat);
    // AI 픽에서 이미 알린 곳은 빼고 센다 — 남은 곳이 없으면 또 보내라고 권하지 않는다
    final canNudge = nudgeRemaining(post) > 0;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        content: ConfettiBurst(
          origin: const Alignment(0, -0.8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64, height: 64,
                decoration: BoxDecoration(color: meta.tint, borderRadius: BorderRadius.circular(20)),
                child: Icon(Icons.campaign_rounded, color: meta.color, size: 34),
              ),
              const SizedBox(height: 16),
              const Text('요청이 올라갔어요!', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: AppColors.dark)),
              const SizedBox(height: 8),
              Text(
                // 실제로 알림이 가는 건 키워드를 등록한 사장님뿐이라 "N곳에 알렸어요"는 사실과 달랐다 (통합테스트 I-28)
                // — 요청 보드에서 볼 수 있는 사장님 수로 말한다
                keepWords('${hosts.isEmpty ? '${post.cat} 사장님들이' : '${post.cat} 사장님 ${hosts.length}곳이'} 요청 보드에서 볼 수 있어요.\n'
                    '${aiPickAlerted > 0 ? 'AI 픽으로 $aiPickAlerted곳엔 이미 알렸어요. ' : ''}'
                    '${canNudge ? (aiPickAlerted > 0 ? '다른 맞는 곳에도 보내면 제안이 더 빨리 와요.' : '맞는 사장님께 직접 보내면 제안이 더 빨리 와요.') : '제안이 오면 바로 알려 드릴게요.'}'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: AppColors.mid, height: 1.6),
              ),
              // 알림을 받은 곳들 — 실제 가게 사진이 겹쳐 보이면 "누군가 보고 있다"가 실감 난다
              if (photos.isNotEmpty) ...[
                const SizedBox(height: 14),
                SizedBox(
                  width: 36.0 + (photos.length - 1) * 26,
                  height: 36,
                  child: Stack(children: [
                    for (var i = 0; i < photos.length; i++)
                      Positioned(
                        left: i * 26.0,
                        child: Container(
                          width: 36, height: 36,
                          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.surface, width: 2.5)),
                          child: ClipOval(child: AppImage(photos[i])),
                        ),
                      ),
                  ]),
                ),
              ],
            ],
          ),
        ),
        actions: [
          // 실서버에서는 키워드를 등록한 사장님에게만 새 요청 알림이 간다 — 올린 그 자리에서 맞는 사장님께 직접 보내게 한다
          if (canNudge)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () async {
                  Navigator.pop(ctx);
                  final n = await showNudgeHostsSheet(context, post);
                  if (n == null || !mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(n > 0 ? '사장님 $n곳에 내 요청을 보냈어요. 제안이 오면 바로 알려 드릴게요' : '알림을 받을 수 있는 사장님이 없었어요. 요청 보드에서는 계속 보여요'),
                    behavior: SnackBarBehavior.floating,
                    backgroundColor: n > 0 ? AppColors.green : AppColors.orange,
                  ));
                },
                icon: const Icon(Icons.send_rounded, size: 18),
                label: const Text('맞는 사장님께 바로 보내기', style: TextStyle(fontWeight: FontWeight.w900)),
                style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              ),
            ),
          SizedBox(
            width: double.infinity,
            child: canNudge
                ? TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: TextButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                    child: const Text('좋아요', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.mid)),
                  )
                : ElevatedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    child: const Text('좋아요', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
          ),
        ],
      ),
    );
  }

  // 🔄 Mock 모드 전용 — 실제 서버가 붙으면 호스트가 보내는 견적이 이 역할을 한다
  void _simulateBids(PostData post) {
    // 데모 카탈로그에서 같은 카테고리 사장님 3명 — 제안 카드에 평점과 "서비스 보기"가 함께 나온다
    final names = <String>{
      for (final s in kServices)
        if (s.id.startsWith('demo-svc-') && s.category == post.cat) s.hostName,
    }.take(3).toList();
    if (names.isEmpty) return;
    const factors = [0.92, 0.84, 0.97];
    final delays = debugMockBidDelays;
    final budget = parseWon(post.budget);
    final base = budget > 0 ? budget : 500000;
    for (var i = 0; i < names.length; i++) {
      Timer(Duration(seconds: delays[i]), () {
        if (!mounted) return;
        final price = ((base * factors[i]) / 1000).round() * 1000;
        final bid = BidItem(
          id: '${post.id}_bid$i',
          hostName: names[i],
          badge: '사장님',
          price: won(price),
          message: '조건 확인했어요. 인원·일정에 맞춘 금액이에요.',
          time: '방금',
          color: catMeta(post.cat).color,
        );
        // 그 사이 수정·거절로 글이 새 객체로 바뀌었을 수 있어 지금 목록의 글에 붙인다 (옛 객체에 붙이면 화면에 안 보인다)
        final i0 = kPosts.indexWhere((p) => p.id == post.id);
        final current = i0 >= 0 ? kPosts[i0] : post;
        final updated = current.copyWith(bids: [bid, ...current.bids]);
        if (i0 >= 0) kPosts[i0] = updated;
        ApiService.mockPutPost(updated);
        ApiService.mockAddQuoteRoom(updated, bid); // 실서버처럼 제안이 오면 그 사장님과의 채팅방이 생긴다
        postsRevision.value++;
        // 실서버의 소켓 알림과 같은 길로 흘려보낸다 — 전에는 알림 목록에만 조용히 넣어
        // Mock 시연에서 "제안 도착" 배너(시연 2단계의 핵심 장면)가 뜨지 않았다. 누르면 이 요청의 제안으로 간다
        ApiService.incomingNotifs.add(NotifItem(
          id: 'notif_${post.id}_$i',
          type: 'quote',
          title: '${names[i]}님이 제안을 보냈어요',
          body: '${wonShort(price)}에 가능해요. 제안을 확인해보세요!',
          time: '방금',
          isRead: false,
          kind: 'QUOTE_RECEIVED',
          targetType: 'POST',
          targetId: post.id,
        ));
      });
    }
  }

  // ✅ 실시간 알림 — 들어오면 알림 목록에 넣고 위에서 배너를 띄운다
  StreamSubscription<NotifItem>? _notifSub;

  @override
  void initState() {
    super.initState();
    _notifSub = ApiService.incomingNotifs.stream.listen(_onIncomingNotif);
    NotificationService.instance.start();
    requestAgain.addListener(_onRequestAgain);
    openMySubPage.addListener(_onOpenMySubPage);
    // 손님/사장님 모드 — 고른 모드가 바뀌거나, 서비스 목록을 받아 기본 모드가 정해지면 탭을 다시 그린다
    _wasHost = isHostMode;
    savedHostMode.addListener(_onModeMaybeChanged);
    postsRevision.addListener(_onModeMaybeChanged);
    loadAppMode();
  }

  bool _wasHost = false;

  void _onModeMaybeChanged() {
    if (!mounted) return;
    final host = isHostMode;
    if (host == _wasHost) return;
    _wasHost = host;
    setState(() {
      // 사장님 모드에는 AI픽(손님용 찾기) 탭이 없다
      if (host && _currentIndex == 2) _currentIndex = 0;
    });
    // 사장님 모드의 두 번째 탭은 요청 보드 (맞는 요청만 모아 보기는 보드 위 배너로)
    if (host) _searchPageKey.currentState?.showRequestBoard();
  }

  void _onOpenMySubPage() {
    final sub = openMySubPage.value;
    if (sub == null) return;
    openMySubPage.value = null;
    if (!mounted) return;
    if (sub == 'hostBoard') {
      // 마이 화면이 아니라 탐색 탭의 요청 보드 (내 서비스에 맞는 요청 모아 보기)
      _onTabTapped(1);
      _searchPageKey.currentState?.updateCategory('전체', mode: 'posts', hostMatch: true);
      return;
    }
    _openMySubPage(sub);
  }

  void _onRequestAgain() {
    final r = requestAgain.value;
    if (r == null) return;
    requestAgain.value = null;
    _openNeeds(r.category, prefill: r.prefill);
  }

  void _onIncomingNotif(NotifItem n) {
    if (!mounted) return;
    if (!kNotifs.any((e) => e.id == n.id)) {
      setState(() => kNotifs.insert(0, n));
    }
    // 열어 둔 채팅방에 온 메시지는 이미 본 것 — 안 읽은 알림으로 쌓이면 대화 한 번에 종 배지가 10이 됐다
    if (n.kind == 'MESSAGE_RECEIVED' && n.targetId != null && n.targetId == openChatRoomId.value) {
      ApiService.markNotifsRead((e) => e.id == n.id);
    } else {
      notifsRevision.value++;
    }
    // 제안 도착·수락·거절·새 요청·예약 결제·취소는 화면의 데이터도 바뀐 것 — 배너만 띄우면 홈의 "제안 N개"·"확정 대기 예약"이 그대로 남는다
    const dataChanging = {'QUOTE_RECEIVED', 'QUOTE_ACCEPTED', 'QUOTE_REJECTED', 'KEYWORD_POST_MATCHED', 'AI_PICK_REQUEST', 'RESERVATION_CONFIRMED', 'RESERVATION_CANCELLED'};
    if (dataChanging.contains(n.kind)) {
      _searchPageKey.currentState?.refreshOnVisit(force: true);
      if (n.kind == 'QUOTE_RECEIVED') _chatPageKey.currentState?.refreshRooms(); // 제안과 함께 생긴 채팅방
    }
    if (mutedNotiTypes.contains(n.type)) return;
    // 지금 보고 있는 채팅방의 메시지는 화면에 이미 나오므로 배너를 띄우지 않는다
    if (n.kind == 'MESSAGE_RECEIVED' && _currentIndex == 3 && n.targetId != null && n.targetId == openChatRoomId.value) return;
    showNotifBanner(
      context,
      title: n.title,
      body: n.body,
      onTap: () {
        // 배너는 5초 동안 남는다 — 그사이 로그아웃·세션 만료로 이 화면이 사라졌으면 아무것도 하지 않는다
        if (!mounted) return;
        ApiService.markNotifsRead((e) => e.id == n.id); // 홈 종 배지도 함께 줄어든다
        _openNotifTarget(n).then((moved) { if (!moved && !n.canOpen && mounted) _onTabTapped(0); }); // 이동 대상이 없으면 홈(종 아이콘)으로
      },
    );
  }

  @override
  void dispose() {
    _notifSub?.cancel();
    requestAgain.removeListener(_onRequestAgain);
    openMySubPage.removeListener(_onOpenMySubPage);
    savedHostMode.removeListener(_onModeMaybeChanged);
    postsRevision.removeListener(_onModeMaybeChanged);
    NotificationService.instance.stop();
    for (final c in _scrollControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ✅ 페이지별 GlobalKey — IndexedStack에서 위젯 인스턴스를 안정적으로 유지
  // setState 시 _pages가 재생성되어도 Key가 같으면 Flutter가 동일 State를 재사용
  final _mainPageKey    = GlobalKey();
  final _searchPageKey  = GlobalKey<SearchPageState>(); // ✅ 타입 지정 → 직접 State 접근 가능
  final _aiPickPageKey  = GlobalKey();
  final _chatPageKey    = GlobalKey<ChatPageState>();
  final _myPageKey      = GlobalKey();

  List<Widget> get _pages => [
    MainPage(
      key: _mainPageKey,
      onRequestQuote: (cat) => _openNeeds(cat),
      onNavigateToSearch: () => _onTabTapped(1),
      onNavigateToAiPick: () => _onTabTapped(2),
      onNavigateToMyPage: () => _onTabTapped(4),
      onOpenReservations: () => _openMySubPage('reservations'),
      onOpenNotifTarget: _openNotifTarget,
      onSearch: (q) {
        _onTabTapped(1);
        _searchPageKey.currentState?.updateCategory('전체', query: q, mode: 'services');
      },
      onNavigateToChat: _navigateToChat,
      onOpenHostRequests: () {
        _onTabTapped(1);
        _searchPageKey.currentState?.updateCategory('전체', mode: 'posts', hostMatch: true);
      },
      onOpenHostReservations: () => _openMySubPage('hostReservations'),
      onOpenMyRequests: () {
        _onTabTapped(1);
        _searchPageKey.currentState?.showMine();
      },
      onOpenOtherRequests: () {
        _onTabTapped(1);
        _searchPageKey.currentState?.updateCategory('전체', mode: 'posts');
      },
    ),
    SearchPage(
      key: _searchPageKey,
      initialCategory: _searchCategory,
      initialQuery: _searchQuery,
      onNavigateToQuote: _pushQuotePage,
      onNavigateToChat: _navigateToChat,
    ),
    AiPickPage(key: _aiPickPageKey, onOpenNeeds: (cat, pre) => _openNeeds(cat, prefill: pre), onBack: () => _onTabTapped(0)),
    ChatPage(
      key: _chatPageKey,
      onUnreadChanged: (count) => setState(() => _chatUnread = count),
      initialHostName: _chatInitialHost,
      initialPostId: _chatInitialPost,
      onOpenReservations: () => _openMySubPage('reservations'),
      onOpenRequest: () => _openNeeds(null),
      onOpenHostRequests: () {
        _onTabTapped(1);
        _searchPageKey.currentState?.updateCategory('전체', mode: 'posts', hostMatch: true);
      },
    ),
    MyPage(key: _myPageKey, newQuote: _pendingNewQuote, onNavigateToSearch: () => _onTabTapped(1), onNavigateToChat: _navigateToChat, initialSubPage: _pendingMyPageSubPage, refreshTrigger: _myPageRefreshTick,
        onExternalSubBack: () {
          final back = _mySubReturnTab;
          _mySubReturnTab = null;
          if (back == null) return false;
          _onTabTapped(back);
          return true;
        }),
  ];

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        // 탭 안에 열린 하위 화면이 있으면 그 화면만 닫는다
        final tabKeys = <GlobalKey>[_mainPageKey, _searchPageKey, _aiPickPageKey, _chatPageKey, _myPageKey];
        final tab = tabKeys[_currentIndex].currentState;
        if (tab is TabBackHandler && (tab as TabBackHandler).handleTabBack()) return;
        // ✅ 홈 탭 아니면 홈으로 이동
        if (_currentIndex != 0) {
          setState(() => _currentIndex = 0);
          return;
        }
        // ✅ 홈 탭에서 뒤로가기 → 앱 종료 확인
        final leave = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text('앱 종료', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            content: const Text('SPACE HUB를 종료할까요?', style: TextStyle(fontSize: 13, color: AppColors.mid)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('취소', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700)),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('종료', style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ) ?? false;
        if (leave && context.mounted) {
          // Flutter 권장 방식: Navigator.pop이 canPop:false면 동작 안 하므로 SystemNavigator 사용
          // ignore: use_build_context_synchronously
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
      body: SafeArea(
        child: IndexedStack(
          // ✅ key 고정 — SearchPage didUpdateWidget으로 카테고리/쿼리 반영
          // ValueKey 제거: 변경 시마다 IndexedStack 전체 재생성되는 버그 방지
          index: _currentIndex,
          children: _pages,
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          height: 64,
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.border, width: 1.5)),
          ),
          child: Row(
            children: [
              _buildCustomTab(icon: Icons.home_rounded, label: '홈', index: 0),
              // 사장님 모드: 홈 · 요청 보드 · 채팅 · 마이 (손님이 찾는 AI픽은 뺀다)
              if (isHostMode)
                _buildCustomTab(icon: Icons.campaign_rounded, label: '요청 보드', index: 1)
              else ...[
                _buildCustomTab(icon: Icons.receipt_long_rounded, label: '탐색', index: 1),
                _buildCustomTab(icon: Icons.auto_awesome_rounded, label: 'AI픽', index: 2, signature: true),
              ],
              _buildCustomTab(icon: Icons.chat_bubble_rounded, label: '채팅', index: 3, badgeCount: _chatUnread),
              _buildCustomTab(icon: Icons.person_rounded, label: '마이', index: 4),
            ],
          ),
        ),
      ),
      ), // Scaffold
    ); // PopScope
  }

  /// signature: 가운데 AI픽 — 초창기 탭바처럼 늘 색이 찬 버튼으로 (이 앱만의 기능이 탭 다섯 개 중 하나로 묻혀 있었다)
  Widget _buildCustomTab({required IconData icon, required String label, required int index, int badgeCount = 0, bool signature = false}) {
    final isSelected = _currentIndex == index;
    final iconWidget = signature
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF6A32D6), Color(0xFFB24DF0)]),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [BoxShadow(color: const Color(0xFF6A32D6).withAlpha(isSelected ? 90 : 50), blurRadius: 10, offset: const Offset(0, 3))],
            ),
            child: Icon(icon, color: Colors.white, size: 20),
          )
        : Icon(
            icon,
            color: isSelected ? AppColors.primary : AppColors.light,
            size: isSelected ? 24 : 22,
          );
    return Expanded(
      child: GestureDetector(
        // 다른 탭으로 옮기면 앞 탭의 안내를 닫는다 (홈 "다시 시도"처럼 액션이 있는 스낵바는 저절로 닫히지 않아
        // 자체 오류 안내가 있는 채팅·예약 내역 화면까지 따라왔다)
        onTap: () {
          if (index != _currentIndex) {
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
            HapticFeedback.selectionClick(); // 탭을 옮길 때 짧은 손맛 — 기본 앱처럼
          } else {
            // 같은 탭을 다시 누르면 그 탭 안에 열린 화면(알림·요청 상세·채팅방·마이 하위 화면)을 닫는다 (Q314)
            // — 전에는 아무 일도 없어서, 안쪽 화면에서 길을 잃은 사람이 탭을 눌러도 탭 첫 화면으로 못 돌아갔다.
            // 탭바를 직접 누를 때만: 화면들이 부르는 _onTabTapped(같은 탭)에서는 닫지 않는다
            _mySubReturnTab = null; // 마이 탭을 눌렀으면 온 탭이 아니라 마이 첫 화면으로
            final tab = <GlobalKey>[_mainPageKey, _searchPageKey, _aiPickPageKey, _chatPageKey, _myPageKey][index].currentState;
            if (tab is TabBackHandler && (tab as TabBackHandler).handleTabBack()) return;
          }
          _onTabTapped(index);
        },
        behavior: HitTestBehavior.opaque,
        child: AnimatedScale(
          scale: isSelected ? 1.05 : 1.0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutBack,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  iconWidget,
                  // ✅ 안읽음 뱃지
                  if (badgeCount > 0)
                    Positioned(
                      right: -6,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(color: AppColors.orange, shape: BoxShape.circle),
                        constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                        child: Text('$badgeCount', style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900), textAlign: TextAlign.center),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                  color: signature ? const Color(0xFF6A32D6) : (isSelected ? AppColors.primary : AppColors.mid),
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

}

// ════════════════════════════════════════════════
// 알림 페이지 (NotificationPage)
// ════════════════════════════════════════════════

