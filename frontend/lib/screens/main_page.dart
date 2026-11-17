import 'package:clock/clock.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/reverse_data.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../services/app_mode.dart';
import '../widgets/auth_kit.dart' show MarkerText;
import 'notification_page.dart';
import 'post_detail_page.dart';
import 'service_detail_page.dart';
import '../core/korean_text.dart';
import '../widgets/common.dart';
import '../widgets/info_sheets.dart';

// ════════════════════════════════════════════════
// 홈 — "사용자가 홈에서 하려는 일" 순서
//  1) 상황에 맞는 인사 (제안 도착 / 결제 대기 / 처음)
//  2) 요청 시작: AI 검색바 · 카테고리 버튼 → 바로 요청서
//  3) 진행 중: 내 요청·예약이 어디까지 왔는지 + 지금 할 행동 (제안 비교 / 결제하기)
//  4) 다른 사람들은 얼마에 받았나: 올라온 요청 티켓
// ════════════════════════════════════════════════
class MainPage extends StatefulWidget {
  final void Function(String? category) onRequestQuote; // null이면 카테고리 선택 시트
  final VoidCallback onNavigateToSearch;
  final VoidCallback onNavigateToAiPick;
  final VoidCallback onNavigateToMyPage;
  final VoidCallback? onOpenReservations; // 마이 > 예약 내역 (결제하기)
  final Future<bool> Function(NotifItem n)? onOpenNotifTarget; // 알림 탭 → 관련 화면 (true: 탭 이동함)
  final ValueChanged<String>? onSearch; // 검색창 → 탐색 > 서비스 예약 검색 결과
  final void Function(String hostName, {String? postId})? onNavigateToChat;
  final VoidCallback? onOpenHostRequests; // 사장님: 내 서비스에 맞는 요청 모아 보기
  final VoidCallback? onOpenHostReservations; // 사장님: 받은 예약 요청
  final VoidCallback? onOpenMyRequests; // 진행 중 전체보기 → 요청 보드 > 내 요청
  final VoidCallback? onOpenOtherRequests; // 다른 사람들의 요청 전체보기 → 요청 보드 > 다른 요청
  const MainPage({
    super.key,
    required this.onRequestQuote,
    required this.onNavigateToSearch,
    required this.onNavigateToAiPick,
    required this.onNavigateToMyPage,
    this.onOpenReservations,
    this.onOpenNotifTarget,
    this.onSearch,
    this.onNavigateToChat,
    this.onOpenHostRequests,
    this.onOpenHostReservations,
    this.onOpenMyRequests,
    this.onOpenOtherRequests,
  });

  @override
  State<MainPage> createState() => _MainPageState();
}

/// 진행 중인 일 하나 — 내 요청이거나 예약
/// 이용 마지막 날(끝나는 날, 없으면 시작일)이 오늘이거나 지났는지 — 날짜를 모르면 false
bool _usageEndedOf(Map<String, dynamic> r) {
  final last = DateTime.tryParse('${r['endDate'] ?? r['startDate'] ?? ''}');
  if (last == null) return false;
  final now = clock.now();
  return !DateTime(last.year, last.month, last.day).isAfter(DateTime(now.year, now.month, now.day));
}

class _Task {
  final PostData? post;
  final Map<String, dynamic>? reservation;
  const _Task({this.post, this.reservation});

  bool get paid => reservation?['paymentStatus'] == 'PAID';
  bool get reserved => reservation != null;
  /// 결제까지 끝났고 이용 마지막 날이 됐거나 지난 예약 — 다음 할 일은 리뷰 (마이 "리뷰 작성 대기"와 같은 기준)
  bool get usageEnded => paid && reservation?['reservationStatus'] == 'CONFIRMED' && _usageEndedOf(reservation!);
  int get bids => post == null ? 0 : bidCountOf(post!);

  /// 0 요청 · 1 제안 도착 · 2 예약 · 3 결제 완료
  int get step => paid ? 3 : (reserved ? 2 : (bids > 0 ? 1 : 0));

  /// 지금 해야 할 일의 급한 정도 (작을수록 위로)
  int get priority => reserved && !paid ? 0 : (step == 1 ? 1 : (step == 0 ? 2 : 3));
}

class _MainPageState extends State<MainPage> implements TabBackHandler {
  bool _showNotifications = false;
  PostData? _selectedPost;
  DateTime? _subClosedAt; // 요청 상세가 자기 뒤로가기로 방금 닫혔는지 (같은 뒤로가기에서 "앱 종료"까지 묻지 않게)

  /// 안드로이드 뒤로가기 — 홈 안에 연 알림·요청 상세를 먼저 닫는다.
  /// 전에는 홈 탭만 이게 없어서, 상세가 닫히면서 "앱 종료" 확인 창까지 같이 떴다 (11/8 에뮬레이터)
  @override
  bool handleTabBack() {
    if (_showNotifications) {
      setState(() => _showNotifications = false);
      return true;
    }
    if (_selectedPost != null) {
      _closeSelectedPost();
      return true;
    }
    final closed = _subClosedAt;
    return closed != null && DateTime.now().difference(closed) < const Duration(milliseconds: 500);
  }

  void _closeSelectedPost() => setState(() {
        _selectedPost = null;
        _subClosedAt = DateTime.now();
      });
  List<Map<String, dynamic>> _reservations = const [];
  final Set<String> _reviewedIds = {}; // 리뷰를 쓴 예약 — 이용 끝난 예약을 진행 중에서 빼는 데 쓴다
  final _scroll = ScrollController();
  bool _scrolled = false;
  int get _notifUnread => kNotifs.where((n) => !n.isRead && !mutedNotiTypes.contains(n.type)).length;

  // 검색창이 비어 있을 때 돌아가며 보여줄 검색 예시
  static const _searchExamples = kSearchExamples;

  void _onModeChanged() {
    if (mounted) setState(() {});
  }

  void _onRevision() {
    if (mounted) setState(() {});
    _loadReservations(); // 제안 수락 → 예약 생성 등을 바로 반영
    _loadHostSummary(); // 사장님 현황(확정 대기 예약)도 함께
  }

  void _onScroll() {
    final s = _scroll.hasClients && _scroll.offset > 4;
    if (s != _scrolled) setState(() => _scrolled = s);
  }

  /// 첫 데이터가 오기 전 — 실서버에서는 홈 조회가 2초 넘게 걸려, 그동안 빈 목록으로 "처음 오신 분" 홈이 보였다가
  /// "제안 2개가 도착했어요"로 바뀌었다(로그인 직후 첫 화면). 그 사이에는 자리 표시만 보여 준다
  late bool _loading = kPosts.isEmpty && kServices.isEmpty;

  @override
  void initState() {
    super.initState();
    postsRevision.addListener(_onRevision);
    savedHostMode.addListener(_onModeChanged);
    notifsRevision.addListener(_onModeChanged); // 알림을 읽으면 종 배지 숫자를 다시 센다
    _scroll.addListener(_onScroll);
    _fetchHomeData();
  }

  @override
  void dispose() {
    postsRevision.removeListener(_onRevision);
    savedHostMode.removeListener(_onModeChanged);
    notifsRevision.removeListener(_onModeChanged);
    _scroll.dispose();
    super.dispose();
  }

  // 홈 + 탐색·마이·알림이 쓰는 전역 데이터를 여기서 채운다
  int _hostPending = 0; // 사장님이 확정해야 할 예약 수
  DateTime? _entranceUntil; // 첫 데이터가 온 직후 잠깐 — 인사·현황·진행 중 카드가 차례로 올라오며 나타난다

  Future<void> _loadHostSummary() async {
    if (ApiService.myServiceCategories().isEmpty) return;
    try {
      final list = await ApiService.fetchHostReservations();
      // 받은 예약 화면과 같은 기준 — 이용일이 지난 대기 예약은 확정할 일이 아니다
      if (mounted) setState(() => _hostPending = list.where((r) => r['reservationStatus'] == 'PENDING' && !reservationStarted(r['startDate'] as String?)).length);
    } catch (_) {
      // 실패해도 홈은 그대로 — 요청 수만 보여준다
    }
  }

  bool _homeFailed = false; // 마지막 홈 불러오기가 실패 — 진행 중이 비어 보여도 "없음"이 아니라 "못 불러옴"

  Future<void> _fetchHomeData() async {
    await ApiService.loadNotiPrefs();
    try {
      final results = await Future.wait([
        ApiService.fetchPosts(),
        ApiService.fetchServices(),
        // 찜 목록은 곁가지 — 하나만 실패해도 홈 전체가 "못 불러옴"으로 비었다. 실패하면 지금 찜 상태를 그대로 둔다
        ApiService.fetchMyWishServiceIds().catchError((_) => wishedServiceIds.value),
        ApiService.fetchMyWishPostIds().catchError((_) => wishedPostIds.value),
        ApiService.fetchNotifications().catchError((_) => List<NotifItem>.of(kNotifs)), // 실패하면 지금 알림을 지우지 않는다
      ]);
      if (!mounted) return;
      setState(() {
        _homeFailed = false;
        kPosts
          ..clear()
          ..addAll(results[0] as List<PostData>);
        kServices
          ..clear()
          ..addAll(results[1] as List<ServiceItem>);
        kServicesLoaded = true;
        wishedServiceIds.value = results[2] as Set<String>;
        wishedPostIds.value = results[3] as Set<String>;
        kNotifs
          ..clear()
          ..addAll(results[4] as List<NotifItem>);
      });
      postsRevision.value++;
      _loadHostSummary();
    } catch (e) {
      // 화면은 이전 데이터로 계속 동작하되, 불러오지 못했다는 사실은 알린다
      if (!mounted) return;
      setState(() => _homeFailed = true);
      // 서버 원문("서버 오류가 발생했습니다.")은 앱 말투와 달라 쓰지 않는다.
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(keepWords(e is ApiException ? '홈 정보를 불러오지 못했어요. 잠시 후 다시 시도해주세요.' : '홈 정보를 불러오지 못했어요. 네트워크 상태를 확인해주세요.')),
        action: SnackBarAction(label: '다시 시도', onPressed: _fetchHomeData),
      ));
    }
    if (mounted && _loading) setState(() { _loading = false; _entranceUntil = DateTime.now().add(const Duration(milliseconds: 1200)); }); // 실패해도 자리 표시는 거둔다(빈 홈 + 다시 시도 안내)
    await _loadReservations();
  }

  Future<void> _loadReservations() async {
    try {
      final list = await ApiService.fetchMyReservations();
      if (mounted) setState(() => _reservations = list);
    } catch (_) {
      // 예약 조회 실패 — 요청 현황만 보여준다
    }
    // 이용이 끝난 예약 중 리뷰를 쓴 것은 진행 중에서 뺀다. 실패하면 "리뷰 쓰기"로 남을 뿐이다
    if (!_reservations.any((r) => r['paymentStatus'] == 'PAID' && _usageEndedOf(r))) return;
    try {
      final reviews = await ApiService.fetchMyReviews();
      if (mounted) {
        setState(() => _reviewedIds
          ..clear()
          ..addAll(reviews.where((r) => r['reservationId'] != null).map((r) => '${r['reservationId']}')));
      }
    } catch (_) {}
  }


  // ── 바로 예약할 수 있어요 — 기준이 있는 추천 ──────────────
  //  · 진행 중인 내 요청이 있으면: 그 요청(카테고리·인원·예산)에 맞는 곳을
  //    인원 수용 → 예산 안 → 평점 순으로, 카드마다 맞는 이유를 보여준다
  //  · 없거나 맞는 곳이 없으면: 카테고리를 직접 골라 평점 높은 순으로
  String _svcCat = '전체';
  // 기준으로 쓸 내 요청 — 손님이 고른 것. 없으면 맞는 곳이 있는 가장 최근 요청.
  // (전에는 kPosts의 첫 요청이라, 목록을 다시 불러오면 순서에 따라 기준이 10만원↔100만원으로 바뀌었다 — 팀 테스트 11/11)
  String? _basisPostId;

  static double _scoreOf(ServiceItem s) => double.tryParse(s.score) ?? 0;
  static int _idNum(PostData p) => int.tryParse(p.id) ?? 0;

  List<Widget> _buildServiceSection() {
    // 사장님이기도 한 손님에게 자기 서비스를 추천하지 않는다
    final me = UserSession.instance.userId;
    final others = kServices.where((s) => me == null || s.hostId != me);
    List<_SvcMatch> matchesFor(PostData basis) =>
        // 이 요청에서 제안을 거절한 사장님은 "맞는 곳"으로 다시 권하지 않는다
        others.where((s) => s.category == basis.cat && !myRejectedHostIds.contains(s.hostId)).map((s) => _SvcMatch.of(s, basis)).toList()
          ..sort((a, b) => b.rank.compareTo(a.rank));
    final openMine = kPosts.where((p) => isMyPost(p) && p.isOpen).toList()..sort((a, b) => _idNum(b).compareTo(_idNum(a)));
    final chosen = openMine.where((p) => p.id == _basisPostId).firstOrNull;
    final basis = chosen ?? openMine.where((p) => matchesFor(p).isNotEmpty).firstOrNull;
    final matches = basis == null ? <_SvcMatch>[] : matchesFor(basis);

    if (basis != null && (matches.isNotEmpty || chosen != null)) {
      return [
        _sectionTitle('내 요청에 맞는 곳',
            sub: '${basis.cat} · ${basis.count} · 예산 ${basis.budget} — 이 요청 기준으로 바로 예약할 수 있는 곳이에요'),
        // 진행 중인 요청이 여럿이면 어느 요청이 기준인지 보이고, 눌러서 바꿀 수 있게
        if (openMine.length > 1)
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
              children: [
                for (final p in openMine)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Semantics(
                      button: true,
                      selected: p.id == basis.id,
                      child: GestureDetector(
                        onTap: () => setState(() => _basisPostId = p.id),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          constraints: const BoxConstraints(maxWidth: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: p.id == basis.id ? AppColors.primary3 : AppColors.surface,
                            borderRadius: BorderRadius.circular(17),
                            border: Border.all(color: p.id == basis.id ? AppColors.primary : AppColors.border),
                          ),
                          child: Text('${p.title} · ${p.budget}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: p.id == basis.id ? FontWeight.w800 : FontWeight.w600,
                                color: p.id == basis.id ? AppColors.primary : AppColors.mid,
                              )),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (openMine.length > 1) const SizedBox(height: 12),
        if (matches.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Text('이 요청에 맞는 곳은 아직 없어요. 사장님 제안을 기다려 보세요', style: TextStyle(fontSize: 13, color: AppColors.mid, fontWeight: FontWeight.w600)),
          )
        else
          _serviceList(matches.take(8).toList(), height: 292, section: 'match'),
        const SizedBox(height: 26),
      ];
    }

    final list = others.where((s) => _svcCat == '전체' || s.category == _svcCat).toList()
      ..sort((a, b) => _scoreOf(b).compareTo(_scoreOf(a)));
    return [
      _sectionTitle('바로 예약할 수 있어요', sub: '제안을 기다리지 않고 지금 바로 예약해도 돼요'),
      SizedBox(
        height: 36,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          children: [
            for (final c in ['전체', ...kCategories.map((c) => c.name)])
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: GestureDetector(
                  onTap: () => setState(() => _svcCat = c),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _svcCat == c ? AppColors.dark : AppColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: _svcCat == c ? AppColors.dark : AppColors.border),
                    ),
                    child: Text(c,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: _svcCat == c ? FontWeight.w800 : FontWeight.w600,
                          color: _svcCat == c ? Colors.white : AppColors.mid,
                        )),
                  ),
                ),
              ),
          ],
        ),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(20, 10, 20, 10),
        child: Row(
          children: [
            Icon(Icons.swap_vert_rounded, size: 14, color: AppColors.light),
            SizedBox(width: 3),
            Text('평점 높은 순', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.light)),
          ],
        ),
      ),
      if (list.isEmpty)
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: Text('이 카테고리에 등록된 서비스가 아직 없어요', style: TextStyle(fontSize: 13, color: AppColors.mid)),
        )
      else
        _serviceList(list.take(8).map((s) => _SvcMatch(s)).toList(), height: 262, section: 'book'),
      const SizedBox(height: 26),
    ];
  }

  Widget _serviceList(List<_SvcMatch> items, {required double height, required String section}) {
    // 사진(120) 아래 글자 영역만 시스템 글씨 크기에 맞춰 늘린다
    final textArea = MediaQuery.textScalerOf(context).scale(height - 120);
    return SizedBox(
      height: 120 + textArea,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
        physics: const BouncingScrollPhysics(),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) => _Pressable(
          onTap: () => _openService(items[i].item, heroTag: 'home_${section}_${items[i].item.id}'),
          child: _ServiceCard(match: items[i], heroTag: 'home_${section}_${items[i].item.id}'),
        ),
      ),
    );
  }

  void _openService(ServiceItem item, {String? heroTag}) {
    Navigator.of(context).push(SlideRoute(
      page: ServiceDetailPage(
        item: item,
        heroTag: heroTag,
        onBack: () => Navigator.of(context).pop(),
        onRequestQuote: () {
          Navigator.of(context).pop();
          widget.onRequestQuote(item.category);
        },
        onNavigateToChat: widget.onNavigateToChat,
      ),
    ));
  }

  /// 내 요청 + 예약을 "할 일" 목록으로 묶는다 (예약은 제안 수락으로 생긴 경우 해당 요청에 붙인다)
  List<_Task> _tasks() {
    // 이용일이 지났는데 결제 안 한 예약은 이제 결제할 수 없다 — "결제할 예약"으로 맨 위에 올리지 않는다
    // 이용이 끝나고 리뷰까지 쓴 예약은 더는 "진행 중"이 아니다 (전에는 지난 예약이 계속 "예약 확인하기"로 남았다 — 전시 APK 점검 11/15)
    final active = _reservations
        .where((r) => r['reservationStatus'] != 'CANCELLED')
        .where((r) => r['paymentStatus'] == 'PAID' || !reservationStarted(r['startDate'] as String?))
        .where((r) => !(r['paymentStatus'] == 'PAID' && _usageEndedOf(r) && _reviewedIds.contains('${r['reservationId']}')))
        .toList();
    final used = <Map<String, dynamic>>{};
    final out = <_Task>[];
    for (final p in kPosts.where(isMyPost)) {
      Map<String, dynamic>? linked;
      for (final r in active) {
        if (p.bids.any((b) => b.id == '${r['quoteId']}')) linked = r;
      }
      if (linked != null) used.add(linked);
      if (!p.isOpen && linked == null) continue; // 마감·완료됐고 진행 중인 예약도 없는 요청은 제외
      out.add(_Task(post: p, reservation: linked));
    }
    for (final r in active) {
      if (!used.contains(r)) out.add(_Task(reservation: r));
    }
    out.sort((a, b) => a.priority.compareTo(b.priority));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    if (_showNotifications) {
      return NotificationPage(
        onBack: () => setState(() => _showNotifications = false),
        onUnreadChanged: (_) => setState(() {}),
        onOpenTarget: (n) async {
          final moved = await widget.onOpenNotifTarget?.call(n) ?? false;
          if (moved && mounted) setState(() => _showNotifications = false); // 다른 탭으로 갔으면 알림 목록은 닫아 둔다
        },
      );
    }
    if (_selectedPost != null) {
      return PostDetailPage(
        post: _selectedPost!,
        onBack: _closeSelectedPost,
        onNavigateToQuote: () {
          final cat = _selectedPost!.cat;
          setState(() => _selectedPost = null);
          widget.onRequestQuote(cat);
        },
        onNavigateToChat: (hostName, {postId}) {
          setState(() => _selectedPost = null);
          widget.onNavigateToChat?.call(hostName, postId: postId);
        },
      );
    }

    final tasks = _tasks();
    final others = kPosts.where((p) => acceptsBids(p) && !isMyPost(p)).toList();
    // 사장님(서비스 등록) — 내 서비스에 맞는 요청, 이용일이 가까운 순
    final myCats = ApiService.myServiceCategories();
    final isHost = myCats.isNotEmpty;
    final hostRequests = isHost ? (kPosts.where((p) => matchesMyService(p, myCats)).toList()..sort((a, b) => (daysLeftOf(a) ?? 999).compareTo(daysLeftOf(b) ?? 999))) : <PostData>[];
    final hostMode = isHostMode;
    final hostDashboard = !isHost
        ? null
        : EntranceFade(playUntil: _entranceUntil, order: 1, child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: _HostDashboard(
              requests: hostRequests.length,
              pending: _hostPending,
              top: hostRequests.take(2).toList(),
              onOpenPost: (p) => setState(() => _selectedPost = p),
              onRequests: widget.onOpenHostRequests,
              onReservations: widget.onOpenHostReservations,
            ),
          ));

    return ColoredBox(
      color: AppColors.surface,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border(bottom: BorderSide(color: _scrolled ? AppColors.border : Colors.transparent)),
            ),
            child: _buildTopBar(),
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _fetchHomeData,
              child: ListView(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                padding: const EdgeInsets.only(bottom: 0),
                // 사장님 모드 — 사장님 할 일만 (손님용 검색·카테고리·진행 중·추천은 손님 모드에서)
                children: hostMode ? _hostHome(hostDashboard, hostRequests.length) : [
                  Padding(padding: const EdgeInsets.fromLTRB(20, 10, 20, 0), child: _loading ? _greetingSkeleton() : EntranceFade(playUntil: _entranceUntil, child: _buildGreeting(tasks))),
                  const SizedBox(height: 18),
                  // 검색창 — 서비스명·지역으로 검색 → 탐색 > 서비스 예약 결과
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _HomeSearchBar(
                      examples: _searchExamples,
                      onSubmit: (q) => widget.onSearch?.call(q),
                    ),
                  ),
                  // AI 픽 입구는 작게 남긴다
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                    child: GestureDetector(
                      onTap: widget.onNavigateToAiPick,
                      behavior: HitTestBehavior.opaque,
                      child: const Row(
                        children: [
                          Icon(Icons.auto_awesome, size: 14, color: AppColors.primary),
                          SizedBox(width: 5),
                          Text('말하듯 적고 싶다면 ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.mid)),
                          Text('AI 픽으로 찾기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: AppColors.primary)),
                          Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.primary),
                        ],
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 24, 20, 12),
                    child: Text('무엇을 제안받을까요?', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.dark)),
                  ),
                  Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 26), child: _buildCategories()),
                  const _Band(),
                  // ── 진행 중 ──
                  if (_loading) ...[
                    _sectionTitle('진행 중'),
                    const Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 26), child: _TaskCardSkeleton()),
                  ] else if (tasks.isEmpty && _homeFailed) ...[
                    // 불러오기 실패를 "진행 중 0 · 첫 조건 올리기"로 보이면 이미 요청한 사람에게 요청이 사라진 것처럼 보인다
                    _sectionTitle('진행 중'),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 26),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                        decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
                        child: Row(
                          children: [
                            const Icon(Icons.wifi_off_rounded, size: 20, color: AppColors.light),
                            const SizedBox(width: 10),
                            const Expanded(child: Text('진행 상황을 불러오지 못했어요', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.mid))),
                            TextButton(onPressed: _fetchHomeData, child: const Text('다시 시도', style: TextStyle(fontWeight: FontWeight.w900))),
                          ],
                        ),
                      ),
                    ),
                  ] else if (tasks.isEmpty) ...[
                    _sectionTitle('진행 중', count: 0, sub: '조건을 올리면 여기서 제안·예약·결제 상황을 볼 수 있어요'),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 26),
                      child: _HowItWorks(onStart: () => widget.onRequestQuote(null)),
                    ),
                  ] else ...[
                    // 전체보기는 내 요청 목록으로 — 전에는 탐색 탭만 열어 서비스 목록이 나왔다 (Q312)
                    _sectionTitle('진행 중', count: tasks.length, onMore: widget.onOpenMyRequests ?? widget.onNavigateToSearch),
                    for (final (i, t) in tasks.take(3).indexed)
                      EntranceFade(playUntil: _entranceUntil, order: 2 + i, child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                        child: _TaskCard(
                          task: t,
                          onOpenPost: (p) => setState(() => _selectedPost = p),
                          onOpenReservations: widget.onOpenReservations ?? widget.onNavigateToMyPage,
                        ),
                      )),
                    const SizedBox(height: 14),
                  ],
                  const _Band(),
                  // ── 바로 예약할 수 있어요 — 실제 등록 서비스 → 상세 → 예약·결제 ──
                  if (kServices.isNotEmpty) ..._buildServiceSection(),
                  // ── 다른 사람들의 요청 ──
                  ColoredBox(
                    color: AppColors.bg,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _sectionTitle('다른 사람들의 요청', sub: '비슷한 조건에 얼마의 제안이 왔는지 참고해보세요', onMore: widget.onOpenOtherRequests ?? widget.onNavigateToSearch),
                        if (_loading)
                          SizedBox(
                            height: 210,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                              itemCount: 2,
                              separatorBuilder: (_, _) => const SizedBox(width: 12),
                              itemBuilder: (_, _) => const SkeletonBox(width: 250, height: 196, radius: 20),
                            ),
                          )
                        else if (others.isEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                            child: Text(_homeFailed ? '요청을 불러오지 못했어요' : '아직 올라온 요청이 없어요', style: const TextStyle(fontSize: 13, color: AppColors.mid)),
                          )
                        else
                          SizedBox(
                            height: 210,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                              physics: const BouncingScrollPhysics(),
                              itemCount: others.length.clamp(0, 6),
                              separatorBuilder: (_, _) => const SizedBox(width: 12),
                              itemBuilder: (_, i) => _Pressable(
                                onTap: () => setState(() => _selectedPost = others[i]),
                                child: _Ticket(post: others[i]),
                              ),
                            ),
                          ),
                        const SizedBox(height: 18),
                        const _Footer(),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── 상단바 ─────────────────────────────────────
  Widget _buildTopBar() {
    final name = UserSession.instance.name;
    return Padding(
      // 종·프로필은 보이는 크기는 그대로, 누르는 영역만 48×48(안드로이드 권장)로 넓힘.
      // 넓힌 만큼 위·오른쪽 여백을 줄여 눈에 보이는 위치는 전과 같게 둔다.
      padding: const EdgeInsets.fromLTRB(20, 8, 10, 0),
      child: Row(
        children: [
          const Text.rich(
            TextSpan(
              text: 'SPACE',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.primary, letterSpacing: -0.3),
              children: [TextSpan(text: ' HUB', style: TextStyle(color: AppColors.dark))],
            ),
          ),
          const SizedBox(width: 10),
          Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: _modeSwitch())),
          const Spacer(),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _showNotifications = true),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                SizedBox(width: 48, height: 48, child: Icon(Icons.notifications_none_rounded, size: 26, color: AppColors.dark, semanticLabel: _notifUnread > 0 ? '알림, 안 읽은 알림 $_notifUnread개' : '알림')),
                if (_notifUnread > 0)
                  Positioned(
                    right: 11,
                    top: 11,
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: AppColors.orange,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.surface, width: 1.5),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Semantics(
            button: true,
            label: '마이페이지',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onNavigateToMyPage,
              child: SizedBox(
                width: 48,
                height: 48,
                child: Center(
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(color: AppColors.primary3, shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: Text(name.isEmpty ? '?' : name.characters.first,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.primary)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── 상황에 맞는 인사 ─────────────────────────────
  /// 불러오는 동안의 인사 — 이름은 바로 보이고, 상황 문구 자리만 자리 표시
  Widget _greetingSkeleton() {
    final name = UserSession.instance.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (name.isNotEmpty)
          Text('$name님,', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppColors.dark, height: 1.32, letterSpacing: -1.1))
        else
          const SkeletonBox(width: 120, height: 28),
        const SizedBox(height: 6),
        const SkeletonBox(width: 210, height: 28),
      ],
    );
  }

  /// 사장님 모드 홈 — 인사(사장님 할 일) → 사장님 현황(맞는 요청·확정 대기) → 사장님 메뉴.
  /// 서비스가 아직 없으면 현황 대신 "첫 서비스 등록"
  List<Widget> _hostHome(Widget? dashboard, int requests) {
    final hasService = ApiService.myServiceCategories().isNotEmpty;
    const headline = TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppColors.dark, height: 1.32, letterSpacing: -1.1);
    final name = UserSession.instance.name;
    Widget tile(IconData icon, Color bg, Color fg, String label, String sub) => Expanded(
          child: _Pressable(
            onTap: () => openMySubPage.value = sub,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
              child: Row(
                children: [
                  Container(width: 36, height: 36, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)), child: Icon(icon, size: 20, color: fg)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(label, maxLines: 2, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark))),
                ],
              ),
            ),
          ),
        );
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
        child: _loading
            ? _greetingSkeleton()
            : EntranceFade(
                playUntil: _entranceUntil,
                child: hasService
                    ? _buildGreeting(const [], hostRequests: requests)
                    : Text.rich(TextSpan(style: headline, children: [
                        TextSpan(text: keepWords(name.isEmpty ? '사장님,\n' : '$name 사장님,\n')),
                        WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: MarkerText(keepWords('첫 서비스'), style: headline)),
                        TextSpan(text: keepWords('를 등록해 보세요')),
                      ])),
              ),
      ),
      const SizedBox(height: 18),
      if (_loading)
        const Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 20), child: _TaskCardSkeleton())
      else if (hasService && dashboard != null)
        dashboard
      else
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(20)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(keepWords('펜션·식당·버스·공간을 등록하면 맞는 손님 요청이 여기 모이고, 견적을 보내 예약까지 받을 수 있어요'),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.dark, height: 1.5)),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => openMySubPage.value = 'hostServices',
                    icon: const Icon(Icons.add_business_rounded, size: 18),
                    label: const Text('서비스 등록하기', style: TextStyle(fontWeight: FontWeight.w900)),
                    style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  ),
                ),
              ],
            ),
          ),
        ),
      const Padding(
        padding: EdgeInsets.fromLTRB(20, 6, 20, 12),
        child: Text('사장님 메뉴', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.dark)),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
        child: Row(children: [
          tile(Icons.store_mall_directory_outlined, AppColors.primary3, AppColors.primary, '내 서비스', 'hostServices'),
          const SizedBox(width: 10),
          tile(Icons.event_available_outlined, AppColors.green3, AppColors.green, '받은 예약', 'hostReservations'),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Row(children: [
          tile(Icons.send_outlined, AppColors.orangeBg, AppColors.orange, '보낸 견적', 'hostQuotes'),
          const SizedBox(width: 10),
          tile(Icons.star_outline_rounded, AppColors.yellowBg, AppColors.yellow, '받은 리뷰', 'hostReviews'),
        ]),
      ),
      Center(
        child: TextButton(
          onPressed: () => setHostMode(false),
          child: const Text('단체 예약을 하려면 손님 모드로', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.mid)),
        ),
      ),
      const SizedBox(height: 28),
      const ColoredBox(color: AppColors.bg, child: Column(children: [SizedBox(height: 18), _Footer(), SizedBox(height: 20)])),
    ];
  }

  /// 손님 ⇄ 사장님 모드 전환 — 배달 앱의 손님 앱·사장님 앱처럼 보는 화면을 나눈다
  Widget _modeSwitch() {
    final host = isHostMode;
    Widget seg(String label, bool on, bool toHost) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: on ? null : () => setHostMode(toHost),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: on ? (toHost ? AppColors.dark : AppColors.primary) : Colors.transparent, borderRadius: BorderRadius.circular(999)),
            child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: on ? Colors.white : AppColors.mid)),
          ),
        );
    // 작은 폰·큰 글씨에서는 두 칸이 너무 작게 줄어든다 → 지금 모드 하나만 보이는 칩(누르면 바뀜)
    final tight = MediaQuery.sizeOf(context).width < 380 || MediaQuery.textScalerOf(context).scale(10) > 11.5;
    if (tight) {
      return Semantics(
        button: true,
        label: host ? '지금 사장님 모드, 눌러서 손님 모드로' : '지금 손님 모드, 눌러서 사장님 모드로',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setHostMode(!host),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(color: host ? AppColors.dark : AppColors.primary, borderRadius: BorderRadius.circular(999)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(host ? '사장님' : '손님', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white)),
              const SizedBox(width: 3),
              const Icon(Icons.swap_horiz_rounded, size: 14, color: Colors.white),
            ]),
          ),
        ),
      );
    }
    return Semantics(
      label: host ? '지금 사장님 모드, 눌러서 손님 모드로' : '지금 손님 모드, 눌러서 사장님 모드로',
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: AppColors.grayBg, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [seg('손님', !host, false), seg('사장님', host, true)]),
      ),
    );
  }

  /// [hostRequests]: 사장님이면 내 서비스에 맞는 요청 수 (아니면 null)
  Widget _buildGreeting(List<_Task> tasks, {int? hostRequests}) {
    const headline = TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppColors.dark, height: 1.32, letterSpacing: -1.1);
    final name = UserSession.instance.name;
    final who = name.isEmpty ? '' : '$name님, ';
    final unpaid = tasks.where((t) => t.reserved && !t.paid).length;
    final offers = tasks.where((t) => t.step == 1).fold<int>(0, (s, t) => s + t.bids);
    final waiting = tasks.where((t) => t.step == 0).length;
    // 사장님은 손님으로 할 일이 없으면 사장님 할 일로 인사한다 ("어떤 모임을 준비해요?"는 손님 말)
    final hostWho = name.isEmpty ? '사장님, ' : '$name 사장님, ';
    final hostIdle = hostRequests != null && unpaid == 0 && offers == 0 && waiting == 0;

    final (String pre, String mark, String post) = hostIdle && _hostPending > 0
        ? ('$hostWho\n', '확정할 예약 $_hostPending건', '이 있어요')
        : hostIdle && hostRequests > 0
            ? ('$hostWho\n', '맞는 요청 $hostRequests건', '이 기다려요')
            : hostIdle
                ? ('$hostWho\n', '새 요청', '을 기다리는 중이에요')
                : unpaid > 0
                    ? ('$who\n', '결제할 예약 $unpaid건', '이 있어요')
                    : offers > 0
                        ? ('$who\n', '제안 $offers개', '가 도착했어요')
                        : waiting > 0
                            ? ('$who\n사장님들이 ', '제안을 준비', ' 중이에요')
                            : ('$who오늘은\n', '어떤 모임', '을 준비해요?');

    return Text.rich(
      TextSpan(
        style: headline,
        children: [
          TextSpan(text: keepWords(pre)),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: MarkerText(keepWords(mark), style: headline), // 큰 글씨에서 "예약 1/건"처럼 끊기지 않게
          ),
          TextSpan(text: keepWords(post)), // 큰 글씨에서 "도착했/어요"로 끊기지 않게
        ],
      ),
    );
  }

  // ── 카테고리 5개 → 바로 요청서 ─────────────────────
  Widget _buildCategories() {
    return Row(
      children: kCategories.map((c) {
        return Expanded(
          child: _Pressable(
            onTap: () => widget.onRequestQuote(c.name),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(18)),
                  child: Icon(c.icon, size: 27, color: c.color),
                ),
                const SizedBox(height: 8),
                // 큰 글씨에서 "전세버/스"로 끊기지 않게 한 줄, 넘치면 살짝 줄인다
                FittedBox(fit: BoxFit.scaleDown, child: Text(c.name, maxLines: 1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark))),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  // ── 섹션 제목 ───────────────────────────────────
  Widget _sectionTitle(String title, {String? sub, int? count, VoidCallback? onMore}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // 톡백: 섹션 제목은 머리글로, "전체보기"는 따로 버튼으로 (전에는 "진행 중 1, 전체보기"가 한 덩어리 버튼이었다)
              Expanded(
                child: Semantics(header: true, child: Text.rich(
                  TextSpan(
                    text: title,
                    children: [
                      if (count != null) TextSpan(text: '  $count', style: const TextStyle(color: AppColors.primary)),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.6),
                )),
              ),
              if (onMore != null)
                Semantics(button: true, container: true, child: GestureDetector(
                  onTap: onMore,
                  behavior: HitTestBehavior.opaque,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('전체보기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.light)),
                        Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.light),
                      ],
                    ),
                  ),
                )),
            ],
          ),
          if (sub != null) ...[
            const SizedBox(height: 3),
            Text(sub, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: AppColors.mid)),
          ],
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════
// 진행 중 — 요청·예약 하나가 지금 어디까지 왔고, 다음에 뭘 하면 되는지
// ════════════════════════════════════════════════
/// 진행 중 카드 모양의 자리 표시 (아이콘·제목·단계 막대·버튼 자리)
class _TaskCardSkeleton extends StatelessWidget {
  const _TaskCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SkeletonBox(width: 40, height: 40, radius: 12),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 180, height: 15),
                    SizedBox(height: 6),
                    SkeletonBox(width: 130, height: 11),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 18),
          SkeletonBox(width: double.infinity, height: 6, radius: 3),
          SizedBox(height: 18),
          SkeletonBox(width: double.infinity, height: 46, radius: 14),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  final _Task task;
  final ValueChanged<PostData> onOpenPost;
  final VoidCallback onOpenReservations;
  const _TaskCard({required this.task, required this.onOpenPost, required this.onOpenReservations});

  static const _steps = ['요청', '제안 도착', '예약', '결제'];

  @override
  Widget build(BuildContext context) {
    final p = task.post;
    final r = task.reservation;
    final meta = catMeta(p?.cat ?? '펜션');
    final title = p?.title ?? (r?['optionName'] as String? ?? '예약');
    final sub = p != null
        ? '${p.loc} · ${p.count} · 예산 ${p.budget}'
        : '${_date(r?['startDate'])} · ${r?['headcount'] ?? '-'}명';
    final dday = _dday(r?['startDate'] as String? ?? _firstDate(p?.schedule ?? p?.deadline));

    // 지금 할 행동
    final (String label, IconData icon, bool primary, VoidCallback onTap) = switch (task.step) {
      2 => ('${won(r?['price'] as int? ?? 0)} 결제하기', Icons.credit_card_rounded, true, () { payTarget.value = '${r?['reservationId']}'; onOpenReservations(); }),
      // 이용이 끝난 예약은 리뷰가 다음 할 일 — 예약 내역에 "리뷰 쓰기" 버튼이 있다
      3 when task.usageEnded => ('이용은 어떠셨어요? 리뷰 쓰기', Icons.rate_review_rounded, true, onOpenReservations),
      3 => ('예약 확인하기', Icons.event_available_rounded, false, onOpenReservations),
      1 => ('제안 ${task.bids}개 비교하고 고르기', Icons.compare_arrows_rounded, true, () => onOpenPost(p!)),
      _ => ('사장님들이 제안을 준비 중이에요', Icons.hourglass_top_rounded, false, () => onOpenPost(p!)),
    };

    final low = p == null ? 0 : lowestBidOf(p);
    final budget = p == null ? 0 : parseWon(p.budget);
    final saved = budget > 0 && low > 0 && low < budget ? ((budget - low) * 100 / budget).round() : 0;

    return _Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: primary ? AppColors.primary.withAlpha(90) : AppColors.border, width: primary ? 1.5 : 1),
          boxShadow: [BoxShadow(color: AppColors.dark.withAlpha(12), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: meta.tint, borderRadius: BorderRadius.circular(12)),
                  child: Icon(meta.icon, size: 21, color: meta.color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 무슨 요청인지가 카드의 핵심 — 큰 글씨에서 "경영학과 MT 30…"로 잘리지 않게 두 줄까지, 단어 단위로
                      Text(keepWords(title), maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.dark)),
                      const SizedBox(height: 2),
                      Text(keepWords(sub), maxLines: 2, overflow: TextOverflow.ellipsis, // 작은 폰·큰 글씨에서 예산이 잘렸다 — 바로 아래 "예산보다 33%↓"의 기준
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.mid)),
                    ],
                  ),
                ),
                if (dday != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(8)),
                    child: Text(dday, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: AppColors.mid)),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            _StepBar(step: task.step, labels: _steps),
            if (task.step == 1 && low > 0) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  const Text('최저 제안', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
                  const SizedBox(width: 6),
                  // 큰 글씨·작은 폰에서 "₩800···"로 잘려 가장 중요한 금액이 안 보였다 — 잘리는 대신 살짝 줄여 다 보인다
                  Expanded(child: Align(alignment: Alignment.centerLeft, child: FittedBox(fit: BoxFit.scaleDown, child: Text(won(low), maxLines: 1, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.3))))),
                  if (saved > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(color: AppColors.green3, borderRadius: BorderRadius.circular(7)),
                      child: Text('예산보다 $saved%↓',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: AppColors.successGreen)),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            Container(
              height: 46,
              decoration: BoxDecoration(
                color: primary ? AppColors.primary : AppColors.bg,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 17, color: primary ? Colors.white : AppColors.mid),
                  const SizedBox(width: 6),
                  // "₩1,200,000 결제하기"·"제안 2개 비교하고 고르기"가 큰 글씨에서 버튼 폭을 넘쳤다(7px) — 한 줄 유지하며 살짝 줄인다
                  Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: primary ? Colors.white : AppColors.mid)))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _date(dynamic iso) => iso is String && iso.length >= 10 ? iso.substring(0, 10).replaceAll('-', '.') : '-';

  static String? _firstDate(String? s) {
    final m = RegExp(r'(\d{4})[.-](\d{2})[.-](\d{2})').firstMatch(s ?? '');
    return m == null ? null : '${m.group(1)}-${m.group(2)}-${m.group(3)}';
  }

  static String? _dday(String? iso) {
    final d = iso == null ? null : DateTime.tryParse(iso);
    if (d == null) return null;
    final now = clock.now();
    final left = DateTime(d.year, d.month, d.day).difference(DateTime(now.year, now.month, now.day)).inDays;
    if (left < 0) return null;
    return left == 0 ? 'D-DAY' : 'D-$left';
  }
}

/// 4단계 진행 표시 — 지난 단계는 채워지고, 현재 단계는 점이 커진다
class _StepBar extends StatelessWidget {
  final int step;
  final List<String> labels;
  const _StepBar({required this.step, required this.labels});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < labels.length; i++) ...[
              if (i > 0)
                Expanded(
                  child: Container(
                    height: 3,
                    decoration: BoxDecoration(
                      color: i <= step ? AppColors.primary : AppColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: i == step ? 14 : 10,
                height: i == step ? 14 : 10,
                decoration: BoxDecoration(
                  color: i <= step ? AppColors.primary : AppColors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: i <= step ? AppColors.primary : AppColors.border, width: 2),
                  boxShadow: i == step ? [BoxShadow(color: AppColors.primary.withAlpha(60), blurRadius: 6)] : null,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        // 단계 이름을 각 점 바로 아래에 — 양 끝은 끝에 붙이고, 가운데는 점 위치를 중심으로
        LayoutBuilder(
          builder: (_, c) {
            final n = labels.length;
            return SizedBox(
              height: 16,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (var i = 0; i < n; i++)
                    Positioned(
                      left: i == n - 1 ? null : (i == 0 ? 0 : c.maxWidth * i / (n - 1)),
                      right: i == n - 1 ? 0 : null,
                      child: FractionalTranslation(
                        translation: Offset(i == 0 || i == n - 1 ? 0 : -0.5, 0),
                        child: Text(labels[i],
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: i == step ? FontWeight.w900 : FontWeight.w600,
                              color: i == step ? AppColors.primary : (i < step ? AppColors.dark : AppColors.light),
                            )),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

// ════════════════════════════════════════════════
// 바로 예약할 수 있어요 — 실제 등록 서비스 카드 (사진 있으면 사진, 없으면 카테고리 색) + 찜
// ════════════════════════════════════════════════
/// 서비스가 내 요청에 얼마나 맞는지 — null이면 판단할 기준 없음(요청 없이 둘러보는 경우)
class _SvcMatch {
  final ServiceItem item;
  final int? headcount;
  final bool? fitsPeople; // 옵션 중 하나라도 인원을 수용하는지
  final bool? inBudget;   // 가장 싼 옵션이 예산 안인지 (1인 가격 카테고리는 × 인원)
  const _SvcMatch(this.item, {this.headcount, this.fitsPeople, this.inBudget});

  factory _SvcMatch.of(ServiceItem s, PostData basis) {
    final people = parseWon(basis.count); // '35명' → 35
    final budget = parseWon(basis.budget);
    final prices = s.options.map((o) => o.price).toList();
    final minPrice = prices.isEmpty ? parseWon(s.price) : prices.reduce((a, b) => a < b ? a : b);
    final perPerson = needSpec(s.category).any((f) => f.key == 'budget' && f.perPerson);
    final total = perPerson ? minPrice * (people > 0 ? people : 1) : minPrice;
    return _SvcMatch(
      s,
      headcount: people,
      fitsPeople: people <= 0 || s.options.isEmpty ? null : s.options.any((o) => o.capacity >= people),
      inBudget: budget <= 0 || minPrice <= 0 ? null : total <= budget,
    );
  }

  /// 정렬 점수 — 인원 수용 > 예산 안 > 평점
  double get rank => (fitsPeople == true ? 100 : 0) + (inBudget == true ? 10 : 0) + (double.tryParse(item.score) ?? 0);
}

class _ServiceCard extends StatelessWidget {
  final _SvcMatch match;
  final String? heroTag; // 누르면 이 사진이 서비스 상세 머리 사진으로 커지며 이어진다
  const _ServiceCard({required this.match, this.heroTag});

  ServiceItem get item => match.item;
  Widget _heroWrap(Widget photo) => heroTag == null ? photo : Hero(tag: heroTag!, child: photo);

  Future<void> _toggleWish(BuildContext context) async {
    if (!await ApiService.toggleWish(item.id) && context.mounted) showWishFailed(context);
  }

  @override
  Widget build(BuildContext context) {
    final meta = catMeta(item.category);
    final reviews = int.tryParse(item.reviewCount) ?? 0;
    return Container(
      width: 220,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 120,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (item.imageUrl != null && item.imageUrl!.isNotEmpty)
                  _heroWrap(Image(image: ResizeImage.resizeIfNeeded(720, null, appImageProvider(item.imageUrl!)), fit: BoxFit.cover, errorBuilder: (_, _, _) => _placeholder(meta)))
                else
                  _placeholder(meta),
                if (item.tag.isNotEmpty)
                  Positioned(
                    left: 10,
                    top: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: AppColors.dark, borderRadius: BorderRadius.circular(8)),
                      child: Text(item.tag, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.white)),
                    ),
                  ),
                Positioned(
                  right: 8,
                  top: 8,
                  child: ValueListenableBuilder<Set<String>>(
                    valueListenable: wishedServiceIds,
                    builder: (_, wished, _) {
                      final on = wished.contains(item.id);
                      return GestureDetector(
                        onTap: () => _toggleWish(context),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(color: Colors.white.withAlpha(235), shape: BoxShape.circle),
                          child: Icon(on ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                              size: 18, color: on ? AppColors.pink : AppColors.mid, semanticLabel: on ? '찜 해제' : '찜하기'),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${meta.name} · ${item.location}', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: meta.color)),
                const SizedBox(height: 3),
                Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.3)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (reviews == 0)
                      const Text('신규', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary))
                    else ...[
                      const Icon(Icons.star_rounded, size: 14, color: Color(0xFFFFB800)),
                      const SizedBox(width: 2),
                      Text(item.score, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: AppColors.dark)),
                      Text(' ($reviews)', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.mid)),
                    ],
                    Flexible(
                      child: Text(' · ${item.hostName}', maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.mid)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(item.price, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.3)),
                // 내 요청 기준으로 맞는 이유
                if (match.fitsPeople != null || match.inBudget != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      if (match.fitsPeople != null) _reason(match.fitsPeople! ? '${match.headcount}명 가능' : '${match.headcount}명 어려움', match.fitsPeople!),
                      if (match.inBudget != null) _reason(match.inBudget! ? '예산 안' : '예산 초과', match.inBudget!),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Widget _reason(String text, bool ok) => Container(
        padding: const EdgeInsets.fromLTRB(5, 3, 8, 3),
        decoration: BoxDecoration(color: ok ? AppColors.green3 : AppColors.bg, borderRadius: BorderRadius.circular(7)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(ok ? Icons.check_rounded : Icons.remove_rounded, size: 12, color: ok ? AppColors.successGreen : AppColors.light),
            const SizedBox(width: 2),
            Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: ok ? AppColors.successGreen : AppColors.light)),
          ],
        ),
      );

  static Widget _placeholder(CatMeta meta) => Container(
        color: meta.tint,
        alignment: Alignment.center,
        child: Icon(meta.icon, size: 46, color: meta.color.withAlpha(150)),
      );
}

// ════════════════════════════════════════════════
// 부품
// ════════════════════════════════════════════════
/// 섹션 사이 회색 띠
class _Band extends StatelessWidget {
  const _Band();
  @override
  Widget build(BuildContext context) => Container(height: 10, color: AppColors.bg);
}


/// 맨 아래 — 고객센터·약관 링크와 사업자 정보
class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    const link = TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid);
    const dot = Text('  ·  ', style: TextStyle(fontSize: 12, color: AppColors.light));
    // 링크처럼 보이지만 눌러도 반응이 없던 바닥글 — 실제 내용을 연다 ("고객센터"는 없는 기능이라 자주 묻는 질문으로)
    Widget tap(String label, VoidCallback onTap) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(label, style: link)),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 12),
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            tap('자주 묻는 질문', () => showFaqSheet(context)),
            dot,
            tap('이용약관', () => showTextSheet(context, '서비스 이용약관', kTermsText)),
            dot,
            tap('개인정보처리방침', () => showTextSheet(context, '개인정보 처리방침', kPrivacyText)),
          ]),
          const SizedBox(height: 4),
          Text(keepWords('SPACE HUB · 펜션 · 식당 · 전세버스 · 워크숍 · 파티룸 역매칭 서비스\n'
              'SPACE HUB는 통신판매중개자로서 거래 당사자가 아니며, 상품 정보와 거래에 대한 책임은 각 판매자에게 있습니다.'),
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w400, color: AppColors.light, height: 1.6)),
          const SizedBox(height: 8),
          const Text('© 2026 SPACE HUB', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.light)),
        ],
      ),
    );
  }
}


// ════════════════════════════════════════════════
// 지금 올라온 요청 — 양옆이 파인 티켓 카드 (절취선 아래 제안 현황)
// ════════════════════════════════════════════════
class _Ticket extends StatelessWidget {
  final PostData post;
  const _Ticket({required this.post});

  static const _avatarColors = [Color(0xFF2B50FF), Color(0xFF12B07B), Color(0xFFFF7A3D), Color(0xFFF0508C)];

  @override
  Widget build(BuildContext context) {
    final meta = catMeta(post.cat);
    final bids = bidCountOf(post);
    final low = lowestBidOf(post);
    final left = daysLeftOf(post);
    final urgent = left != null && left >= 0 && left <= 3;
    final hosts = post.bids.map((b) => b.hostName).toList();

    // 절취선·양옆 홈 위치 때문에 높이가 고정된 카드 — 시스템 글씨 확대는 1.15배까지만
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: SizedBox(
      width: 268,
      child: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [BoxShadow(color: AppColors.dark.withAlpha(12), blurRadius: 14, offset: const Offset(0, 6))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 위: 요청 내용 — 높이를 고정해야 절취선과 양옆 홈이 항상 맞는다
                Container(
                  height: _topHeight,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.fromLTRB(6, 4, 9, 4),
                            decoration: BoxDecoration(color: meta.tint, borderRadius: BorderRadius.circular(20)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(meta.icon, size: 13, color: meta.color),
                                const SizedBox(width: 4),
                                Text(meta.name, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: meta.color)),
                              ],
                            ),
                          ),
                          const Spacer(),
                          if (left != null && left >= 0)
                            Text(left == 0 ? 'D-DAY' : 'D-$left',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: urgent ? AppColors.orange : AppColors.light)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(post.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark, height: 1.3, letterSpacing: -0.3)),
                      const SizedBox(height: 4),
                      Text('${post.loc} · ${post.count} · 예산 ${post.budget}', maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.mid)),
                      const SizedBox(height: 10),
                      // 태그 — 한 줄만, 넘치면 잘라낸다
                      SizedBox(
                        height: 24,
                        child: ClipRect(
                          child: Wrap(
                            spacing: 5,
                            clipBehavior: Clip.hardEdge,
                            children: (post.tags.isEmpty ? [meta.name] : post.tags).take(3).map((t) => Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(8)),
                                  child: Text('#$t', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.mid)),
                                )).toList(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // 절취선
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14),
                  child: SizedBox(height: 1, width: double.infinity, child: CustomPaint(painter: _DashPainter())),
                ),
                // 아래: 제안 현황
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 14, 14),
                  child: Row(
                    children: [
                      if (hosts.isEmpty)
                        Container(
                          width: 28,
                          height: 28,
                          decoration: const BoxDecoration(color: AppColors.bg, shape: BoxShape.circle),
                          child: const Icon(Icons.hourglass_top_rounded, size: 15, color: AppColors.light),
                        )
                      else
                        SizedBox(
                          width: 28.0 + (hosts.length.clamp(1, 3) - 1) * 18,
                          height: 28,
                          child: Stack(
                            children: [
                              for (var i = 0; i < hosts.length && i < 3; i++)
                                Positioned(
                                  left: i * 18,
                                  child: Container(
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      color: _avatarColors[i % _avatarColors.length],
                                      shape: BoxShape.circle,
                                      border: Border.all(color: AppColors.surface, width: 2),
                                    ),
                                    alignment: Alignment.center,
                                    // 제안한 사장님의 서비스 사진이 있으면 사진으로 — 이니셜 동그라미만 줄지어 있어 실제 가게가 제안한 느낌이 약했다
                                    child: switch (hostPhotoOf(hosts[i], cat: post.cat)) {
                                      final url? => ClipOval(child: SizedBox.expand(child: AppImage(url))),
                                      _ => Text(hosts[i].characters.first, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white)),
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: bids == 0
                            ? const Text('첫 제안을 기다리는 중', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid))
                            : Text.rich(
                                TextSpan(
                                  text: '제안 $bids개',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: AppColors.primary),
                                  children: [
                                    if (low > 0)
                                      TextSpan(text: '  최저 ${wonShort(low)}', style: const TextStyle(color: AppColors.dark)),
                                  ],
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                      ),
                      Container(
                        width: 28,
                        height: 28,
                        decoration: const BoxDecoration(color: AppColors.dark, shape: BoxShape.circle),
                        child: const Icon(Icons.arrow_forward_rounded, size: 15, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // 양옆 반원 홈 (절취선 위치) — 바탕색으로 칠해 파인 것처럼 보이게
          Positioned(left: -9, top: _notchTop, child: _notch()),
          Positioned(right: -9, top: _notchTop, child: _notch()),
        ],
      ),
      ),
    );
  }

  static const double _topHeight = 140;
  static const double _notchTop = _topHeight - 9;

  static Widget _notch() => Container(
        width: 18,
        height: 18,
        decoration: const BoxDecoration(color: AppColors.bg, shape: BoxShape.circle),
      );
}

class _DashPainter extends CustomPainter {
  const _DashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1.4;
    var x = 0.0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, 0), Offset(x + 5, 0), p);
      x += 9;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}


/// 홈 검색창 — 비어 있으면 검색 예시가 3초마다 위로 넘어가며 바뀐다. 입력 후 검색 → 탐색 > 서비스 예약
class _HomeSearchBar extends StatefulWidget {
  final List<String> examples;
  final ValueChanged<String> onSubmit;
  const _HomeSearchBar({required this.examples, required this.onSubmit});

  @override
  State<_HomeSearchBar> createState() => _HomeSearchBarState();
}

class _HomeSearchBarState extends State<_HomeSearchBar> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  int _i = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted && _ctrl.text.isEmpty && !_focus.hasFocus) setState(() => _i++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    final q = _ctrl.text.trim();
    _focus.unfocus();
    _ctrl.clear();
    widget.onSubmit(q);
  }

  @override
  Widget build(BuildContext context) {
    final on = _focus.hasFocus;
    final example = widget.examples[_i % widget.examples.length];
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 58,
      padding: const EdgeInsets.fromLTRB(18, 0, 7, 0),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: on ? AppColors.primary : AppColors.border, width: on ? 2 : 1.5),
        boxShadow: [
          BoxShadow(color: (on ? AppColors.primary : AppColors.dark).withAlpha(on ? 30 : 12), blurRadius: 18, offset: const Offset(0, 6)),
        ],
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 22, color: on ? AppColors.primary : AppColors.dark),
          const SizedBox(width: 10),
          Expanded(
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                // 비어 있을 때만 — 돌아가는 검색 예시
                if (_ctrl.text.isEmpty)
                  IgnorePointer(
                    child: ClipRect(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 380),
                        transitionBuilder: (child, anim) {
                          final incoming = child.key == ValueKey(_i);
                          return SlideTransition(
                            position: Tween(begin: Offset(0, incoming ? 0.8 : -0.8), end: Offset.zero).animate(anim),
                            child: FadeTransition(opacity: anim, child: child),
                          );
                        },
                        child: Align(
                          key: ValueKey(_i),
                          alignment: Alignment.centerLeft,
                          child: Text.rich(
                            TextSpan(
                              text: example,
                              style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.mid),
                              children: const [TextSpan(text: '  검색해보세요', style: TextStyle(fontWeight: FontWeight.w400, color: AppColors.light))],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15),
                          ),
                        ),
                      ),
                    ),
                  ),
                TextField(
                  controller: _ctrl,
                  focusNode: _focus,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _submit(),
                  textInputAction: TextInputAction.search,
                  cursorColor: AppColors.primary,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.dark),
                  decoration: const InputDecoration(border: InputBorder.none, isDense: true),
                ),
              ],
            ),
          ),
          // 검색 버튼 — 브랜드 그라디언트 원형, 입력이 있으면 살짝 커지며 "누를 수 있다"는 신호
          // 화면 읽기에서 이름 없는 "버튼"으로만 읽혔다 → "검색"
          Semantics(
            button: true,
            label: '검색',
            child: _Pressable(
            onTap: _submit,
            child: AnimatedScale(
              scale: _ctrl.text.isNotEmpty ? 1.0 : 0.9,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutBack,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.primary, AppColors.purple2],
                  ),
                  boxShadow: [BoxShadow(color: AppColors.primary.withAlpha(70), blurRadius: 12, offset: const Offset(0, 4))],
                ),
                child: const Icon(Icons.arrow_forward_rounded, size: 21, color: Colors.white),
              ),
            ),
          ),
          ),
        ],
      ),
    );
  }
}

/// 누르면 살짝 눌렸다 튀어나오는 탭 영역
class _Pressable extends StatefulWidget {
  final VoidCallback? onTap;
  final Widget child;
  const _Pressable({required this.child, this.onTap});

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.96 : 1,
        duration: Duration(milliseconds: _down ? 90 : 220),
        curve: _down ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}


/// 처음 온 사람용 — 세 단계 안내 + 시작 버튼
class _HowItWorks extends StatelessWidget {
  final VoidCallback onStart;
  const _HowItWorks({required this.onStart});

  static const _steps = [
    (Icons.edit_note_rounded, '조건 올리기', '날짜·인원·예산'),
    (Icons.mark_email_unread_rounded, '제안 비교', '사장님이 먼저'),
    (Icons.verified_rounded, '예약·결제', '앱에서 바로'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // 높이를 고정하지 않고 세 칸 중 가장 큰 높이에 맞춘다 — 시스템 글씨를 키워도 넘치지 않게
        IntrinsicHeight(
          child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < _steps.length; i++) ...[
              if (i > 0) const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.border),
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(minHeight: 112),
                  padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
                  decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(16)),
                  child: Column(
                    children: [
                      // 아이콘 + 순서 번호
                      SizedBox(
                        width: 44,
                        height: 38,
                        child: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.center,
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: const BoxDecoration(color: AppColors.surface, shape: BoxShape.circle),
                              child: Icon(_steps[i].$1, size: 20, color: AppColors.primary),
                            ),
                            Positioned(
                              right: -2,
                              top: -4,
                              child: Container(
                                width: 18,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: AppColors.bg, width: 2),
                                ),
                                alignment: Alignment.center,
                                child: Text('${i + 1}', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.white)),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(_steps[i].$2, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.dark)),
                      const SizedBox(height: 2),
                      Text(_steps[i].$3, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.mid)),
                    ],
                  ),
                ),
              ),
            ],
          ],
          ),
        ),
        const SizedBox(height: 14),
        // 시작 버튼 — 브랜드 그라디언트 + 얻는 것(제안 받기)을 문구에 + 흰 원 화살표
        _Pressable(
          onTap: onStart,
          child: Container(
            // 보통은 58 높이, 아주 큰 글씨로 두 줄 문구가 더 길면 늘어난다
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsets.fromLTRB(20, 6, 8, 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: const LinearGradient(colors: [AppColors.primary, AppColors.purple2]),
              boxShadow: [BoxShadow(color: AppColors.primary.withAlpha(60), blurRadius: 16, offset: const Offset(0, 6))],
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('1분이면 끝나요', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xCCFFFFFF))),
                      Text('첫 조건 올리고 제안 받기', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white)),
                    ],
                  ),
                ),
                Container(
                  width: 42,
                  height: 42,
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: const Icon(Icons.arrow_forward_rounded, size: 21, color: AppColors.primary),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}


/// 사장님 현황 — 내 서비스에 맞는 새 요청과 확정을 기다리는 예약
class _HostDashboard extends StatelessWidget {
  final int requests;
  final int pending;
  final List<PostData> top; // 바로 제안할 수 있게 미리 보여 줄 맞는 요청 (최대 2건)
  final ValueChanged<PostData> onOpenPost;
  final VoidCallback? onRequests;
  final VoidCallback? onReservations;
  const _HostDashboard({required this.requests, required this.pending, required this.top, required this.onOpenPost, this.onRequests, this.onReservations});

  // 요청 한 줄 — 무엇을(카테고리·제목), 어디서·몇 명·예산, 언제까지 + "제안하기"
  Widget _request(PostData p) {
    final meta = catMeta(p.cat);
    final days = daysLeftOf(p);
    final offered = p.bidCount > 0 ? ' · 견적 ${p.bidCount}' : ''; // 사장님 화면은 "견적"(손님 화면만 "제안") — Q327
    return Semantics(
      button: true,
      label: '${p.title} 요청에 견적 보내기',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onOpenPost(p),
        child: Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14)),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: meta.tint, borderRadius: BorderRadius.circular(10)),
                child: Icon(meta.icon, size: 18, color: meta.color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
                    const SizedBox(height: 2),
                    Text(keepWords('${p.loc} · ${p.count} · ${p.budget}$offered'), maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.mid)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (days != null)
                    Text(days == 0 ? '오늘' : 'D-$days', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: days <= 3 ? AppColors.orange : AppColors.light)),
                  const SizedBox(height: 2),
                  const Text('견적 보내기 ›', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: AppColors.primary)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(String label, int count, String unit, VoidCallback? onTap) => Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('$count', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: count > 0 ? AppColors.primary : AppColors.dark)),
                    const SizedBox(width: 2),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(unit, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
                    ),
                    const Spacer(),
                    const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.light),
                  ],
                ),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.storefront_rounded, size: 18, color: AppColors.primary),
              SizedBox(width: 6),
              Text('사장님 현황', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.dark)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _tile('맞는 새 요청', requests, '건', onRequests),
              const SizedBox(width: 10),
              _tile('확정 대기 예약', pending, '건', onReservations),
            ],
          ),
          if (top.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (final p in top) _request(p),
          ],
        ],
      ),
    );
  }
}
