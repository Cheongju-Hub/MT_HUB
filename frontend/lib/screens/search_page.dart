import 'package:clock/clock.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../core/korean_text.dart';
import '../models/models.dart';
import '../models/reverse_data.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../services/app_mode.dart' show isHostMode;
import '../widgets/common.dart';
import 'post_detail_page.dart';
import 'service_detail_page.dart';

// ════════════════════════════════════════════════
// 탐색 — 두 가지 모드
//  · 서비스 예약: 등록된 서비스를 이름·지역·호스트·특징으로 검색 → 상세 → 바로 예약
//  · 요청 보드: 내 요청(제안 현황) / 다른 사람들의 요청
//  홈 검색창은 서비스 예약 모드로 검색어를 들고 들어온다 (updateCategory)
// ════════════════════════════════════════════════
class SearchPage extends StatefulWidget {
  final VoidCallback onNavigateToQuote;
  final void Function(String hostName, {String? postId})? onNavigateToChat;
  final String initialCategory;
  final String initialQuery;
  const SearchPage({
    super.key,
    required this.onNavigateToQuote,
    this.onNavigateToChat,
    this.initialCategory = '전체',
    this.initialQuery = '',
  });

  @override
  State<SearchPage> createState() => SearchPageState();
}

enum _Mode { services, requests }

/// 검색용 표기 통일 — 같은 뜻 다른 표기를 하나로 (바베큐·바비큐·BBQ, 워크샵·워크숍)
/// ⚠️ 검색어 강조 위치가 어긋나지 않도록 글자 수가 같은 표기끼리만 바꾼다
String _norm(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'바베큐|바베규|바비규|bbq'), '바비큐')
    .replaceAll('워크샵', '워크숍');

class SearchPageState extends State<SearchPage> with AutomaticKeepAliveClientMixin implements TabBackHandler {
  @override
  bool handleTabBack() {
    if (_selectedPost == null) return false;
    setState(() => _selectedPost = null);
    return true;
  }

  _Mode _mode = _Mode.services;

  // 서비스 예약
  late String _svcCat = widget.initialCategory;
  late final _svcCtrl = TextEditingController(text: widget.initialQuery);
  final _svcFocus = FocusNode();
  String _svcSort = '추천순';
  int _minPeople = 0; // 단체 인원 조건 — 옵션 최대 수용 인원 기준
  static const _peopleSteps = [0, 20, 40, 60];
  String _region = '지역 무관'; // 지역 조건 — 서비스 주소로 판단 (Q303)
  bool _loadingServices = false;
  bool _servicesFailed = false;
  bool _postsFailed = false; // 요청 목록을 못 불러옴 — 비어 있어도 "요청이 없어요"가 아니라 다시 시도를 보여 준다
  bool _retryingPosts = false;
  static const _svcSorts = ['추천순', '평점순', '리뷰 많은순', '낮은 가격순'];
  // 정렬마다 무엇을 기준으로 줄 세우는지 — "추천순은 어떤 기준인지" 설명 (팀 테스트 11/11)
  static const _sortHints = {
    '추천순': '평점이 높고 리뷰가 많을수록 위로 (리뷰가 적으면 평점 비중을 낮춰요)',
    '평점순': '별점 평균이 높은 순',
    '리뷰 많은순': '리뷰 수가 많은 순',
    '낮은 가격순': '가장 싼 옵션 기준 · 가격 문의는 맨 뒤',
    '최신순': '최근에 올라온 요청부터',
    '제안 많은순': '사장님 제안을 많이 받은 요청부터',
    '이용일 임박순': '이용 날짜가 가까운 요청부터',
  };
  static const _popularKeywords = kPopularKeywords;

  // 요청 보드
  bool? _mineSel; // null = 자동 (내 요청이 있으면 내 요청부터)
  bool _matchOnly = false; // 호스트: 내 서비스에 맞는 요청만 보기
  String _cat = '전체';
  final _searchCtrl = TextEditingController();
  final Set<String> _keywordsAdded = {}; // 이 화면에서 알림을 켠 검색어

  Future<void> _addKeywordAlert(String keyword) async {
    String message;
    var ok = false;
    try {
      await ApiService.addKeywordAlert(keyword);
      ok = true;
      message = '‘$keyword’ 들어간 새 요청이 올라오면 알려드릴게요. 마이 > 알림 설정에서 바꿀 수 있어요';
    } catch (e) {
      // 이미 등록한 키워드면 켜진 것으로 본다 — 서버 문구(중복·개수 초과)는 그대로 보여 준다
      message = ApiService.errorMessage(e, fallback: '알림을 켜지 못했어요. 잠시 후 다시 시도해주세요');
      ok = message.contains('이미');
    }
    if (!mounted) return;
    if (ok) setState(() => _keywordsAdded.add(keyword));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(keepWords(message)),
      behavior: SnackBarBehavior.floating,
      backgroundColor: ok ? AppColors.primary : AppColors.orange,
      duration: const Duration(seconds: 3),
    ));
  }
  String _sort = '최신순';
  PostData? _selectedPost;
  static const _sorts = ['최신순', '제안 많은순', '이용일 임박순'];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    postsRevision.addListener(_onRevision);
    _ensureServices();
  }

  @override
  void dispose() {
    postsRevision.removeListener(_onRevision);
    _svcCtrl.dispose();
    _svcFocus.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onRevision() {
    if (mounted) setState(() {});
  }

  /// 홈을 거치지 않고 들어온 경우를 대비해 서비스 목록이 비어 있으면 불러온다
  Future<void> _ensureServices() async {
    if (kServicesLoaded || kServices.isNotEmpty || _loadingServices) return;
    setState(() { _loadingServices = true; _servicesFailed = false; });
    try {
      final list = await ApiService.fetchServices();
      if (mounted && kServices.isEmpty) kServices.addAll(list);
      kServicesLoaded = true;
    } catch (_) {
      _servicesFailed = true; // "서비스가 없다"가 아니라 "못 불러왔다"고 알린다
    }
    if (mounted) setState(() => _loadingServices = false);
  }

  /// 사장님 모드로 바뀌면 요청 보드로 — 이미 요청 보드면 지금 고른 보기(맞는 요청만 등)를 그대로 둔다
  void showRequestBoard() {
    if (_mode == _Mode.requests) return;
    updateCategory('전체', mode: 'posts');
  }

  /// 외부(홈 검색창 등)에서 열 때 — mode: 'services'(기본) | 'posts'
  void updateCategory(String category, {String query = '', String? mode, bool hostMatch = false}) {
    setState(() {
      _selectedPost = null;
      if (mode == 'posts') {
        _mode = _Mode.requests;
        _cat = category;
        _searchCtrl.text = query;
        _mineSel = false;
        _matchOnly = hostMatch;
      } else {
        _mode = _Mode.services;
        _svcCat = category;
        _svcCtrl.text = query;
        _svcCtrl.selection = TextSelection.collapsed(offset: query.length);
      }
    });
    _ensureServices();
  }

  /// 요청을 올린 직후 "요청 보드 > 내 요청"으로 전환
  void showMine() {
    setState(() {
      _mode = _Mode.requests;
      _mineSel = true;
      _cat = '전체';
      _searchCtrl.clear();
      _selectedPost = null;
    });
  }

  DateTime? _lastVisitRefresh;

  /// 홈·탐색 탭에 들어올 때 요청글을 조용히 다시 받는다 (30초에 한 번까지 — 글마다 견적 조회가 따라붙는다).
  /// 처음 받은 목록만 쓰면 앱을 켜 둔 사장님에게 새 손님 요청이 보이지 않았다
  Future<void> refreshOnVisit({bool force = false}) async {
    final now = clock.now();
    if (!force && _lastVisitRefresh != null && now.difference(_lastVisitRefresh!) < const Duration(seconds: 30)) return;
    _lastVisitRefresh = now;
    try {
      final posts = await ApiService.fetchPosts();
      if (_postsFailed && mounted) setState(() => _postsFailed = false);
      if (posts.isEmpty) return; // 빈 결과로 화면의 목록을 지우지 않는다
      kPosts..clear()..addAll(posts);
      postsRevision.value++;
      if (mounted) setState(() {});
    } catch (_) {
      // 조용한 새로고침 — 실패해도 지금 목록을 그대로 보여준다. 목록이 비어 있을 때만 실패를 화면에 알린다
      if (mounted) setState(() => _postsFailed = true);
    }
  }

  Future<void> _retryPosts() async {
    setState(() => _retryingPosts = true);
    await refreshOnVisit(force: true);
    if (mounted) setState(() => _retryingPosts = false);
  }

  /// 당겨서 새로고침 — 요청글·서비스를 다시 받아 모든 화면에 반영
  Future<void> _refreshAll() async {
    try {
      final posts = await ApiService.fetchPosts();
      final services = await ApiService.fetchServices();
      kPosts..clear()..addAll(posts);
      kServices..clear()..addAll(services);
      kServicesLoaded = true;
      postsRevision.value++;
      if (mounted) setState(() => _servicesFailed = false);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ApiService.errorMessage(e, fallback: '새로고침하지 못했어요')),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: const Duration(seconds: 2),
      ));
    }
  }

  // ── 서비스 검색 ────────────────────────────────
  String get _svcQuery => _svcCtrl.text.trim();

  bool _svcMatches(ServiceItem s) {
    final q = _norm(_svcQuery);
    if (q.isEmpty) return true;
    final words = q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final hay = _norm([s.title, s.location, s.category, s.hostName, s.description, ...s.chips, ...s.highlights].join(' '));
    return words.every(hay.contains); // 여러 단어면 모두 포함
  }

  bool _fitsPeople(ServiceItem s) {
    if (_minPeople == 0) return true;
    final most = s.options.isEmpty ? 0 : s.options.map((o) => o.capacity).reduce(math.max);
    return most >= _minPeople;
  }

  // 탐색 지역 버튼 — 요청서 지역 칸과 같은 묶음. 주소(시·도/시·군)로 판단한다
  static const _regionWords = {
    '청주·충북': ['충북', '충청북도', '청주', '충주', '제천', '보은', '괴산', '옥천', '영동', '진천', '음성', '증평', '단양'],
    '충남·대전': ['충남', '충청남도', '대전', '세종', '공주', '천안', '아산', '보령', '태안', '논산', '부여', '당진', '서산'],
    '경기': ['경기', '서울', '인천', '가평', '양평', '용인', '수원', '파주', '포천', '이천'],
    '강원': ['강원', '강릉', '속초', '춘천', '평창', '양양', '원주', '홍천', '삼척', '동해'],
  };

  static String? _regionOf(ServiceItem s) {
    final where = s.location.trim().isEmpty ? s.title : s.location;
    for (final e in _regionWords.entries) {
      if (e.value.any(where.contains)) return e.key;
    }
    return null;
  }

  bool _fitsRegion(ServiceItem s) => _region == '지역 무관' || _regionOf(s) == _region;

  /// 실제로 서비스가 있는 지역만 버튼으로 — 눌렀는데 0건인 버튼은 전시장에서 실망만 준다
  List<String> get _regionChoices {
    final have = kServices.map(_regionOf).toSet();
    final list = _regionWords.keys.where(have.contains).toList();
    if (_region != '지역 무관' && !list.contains(_region)) list.add(_region);
    return list.length < 2 ? const [] : ['지역 무관', ...list];
  }

  static double _rating(ServiceItem s) => double.tryParse(s.score) ?? 0;
  static int _reviews(ServiceItem s) => int.tryParse(s.reviewCount) ?? 0;
  static int _price(ServiceItem s) {
    final p = s.options.map((o) => o.price).toList();
    return p.isEmpty ? parseWon(s.price) : p.reduce(math.min);
  }

  List<ServiceItem> get _svcResults {
    final list = kServices.where((s) => (_svcCat == '전체' || s.category == _svcCat) && _svcMatches(s) && _fitsPeople(s) && _fitsRegion(s)).toList();
    switch (_svcSort) {
      case '평점순':
        list.sort((a, b) => _rating(b).compareTo(_rating(a)));
      case '리뷰 많은순':
        list.sort((a, b) => _reviews(b).compareTo(_reviews(a)));
      case '낮은 가격순': // 가격 문의(0원)는 비교할 값이 없으니 맨 뒤로
        int key(ServiceItem s) => _price(s) > 0 ? _price(s) : 1 << 31;
        list.sort((a, b) => key(a).compareTo(key(b)));
      default: // 추천순 — 평점에 리뷰 수 가중
        double rec(ServiceItem s) => _rating(s) * math.log(_reviews(s) + 3);
        list.sort((a, b) => rec(b).compareTo(rec(a)));
    }
    return list;
  }

  void _openService(ServiceItem s, {String? heroTag}) {
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(SlideRoute(
      page: ServiceDetailPage(
        item: s,
        heroTag: heroTag,
        onBack: () => Navigator.of(context).pop(),
        onRequestQuote: () {
          Navigator.of(context).pop();
          widget.onNavigateToQuote();
        },
        onNavigateToChat: widget.onNavigateToChat,
      ),
    ));
  }

  void _searchKeyword(String k) {
    setState(() {
      _svcCtrl.text = k;
      _svcCtrl.selection = TextSelection.collapsed(offset: k.length);
    });
    FocusScope.of(context).unfocus();
  }

  // ── 요청 보드 ──────────────────────────────────
  bool get _mine => !isHostMode && (_mineSel ?? kPosts.any(isMyPost)); // 사장님 모드에는 내 요청 탭이 없다 (Q304)
  /// 사장님 모드는 요청 보드만 — 서비스 예약(손님이 찾는 곳)·조건 올리기는 손님 모드에서 (Q304)
  _Mode get _shown => isHostMode ? _Mode.requests : _mode;
  bool get _matchOn => _matchOnly && isHostMode; // 사장님 모드에서 켠 "맞는 요청만"이 손님 모드까지 따라오지 않게

  bool _matchesQuery(PostData p) {
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [p.title, p.loc, p.cat, p.detail, ...p.tags].any((s) => s.toLowerCase().contains(q));
  }

  /// 호스트가 아직 견적을 보내지 않은, 내 서비스와 같은 카테고리의 모집 중인 요청
  bool _matchesMyService(PostData p, Set<String> categories) => matchesMyService(p, categories);

  List<PostData> get _visible {
    final categories = ApiService.myServiceCategories();
    final list = newestFirst(kPosts)
        .where((p) => !_matchOn || _mine || _matchesMyService(p, categories))
        .where((p) => (_mine ? isMyPost(p) : !isMyPost(p)) && (_cat == '전체' || p.cat == _cat) && _matchesQuery(p))
        .toList();
    if (_sort == '제안 많은순') {
      list.sort((a, b) => bidCountOf(b).compareTo(bidCountOf(a)));
    } else if (_sort == '이용일 임박순') {
      list.sort((a, b) => (daysLeftOf(a) ?? 9999).compareTo(daysLeftOf(b) ?? 9999));
    }
    // 마감(이용일 지남 포함)은 정렬과 상관없이 맨 아래 — 날짜가 지난 요청이 "임박순" 맨 위나 사장님 목록 첫 줄에 오지 않게
    return [...list.where(acceptsBids), ...list.where((p) => !acceptsBids(p))];
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_selectedPost != null) {
      return PostDetailPage(
        post: _selectedPost!,
        onBack: () => setState(() => _selectedPost = null),
        onNavigateToQuote: () {
          setState(() => _selectedPost = null);
          widget.onNavigateToQuote();
        },
        onNavigateToChat: (hostName, {postId}) {
          setState(() => _selectedPost = null);
          widget.onNavigateToChat?.call(hostName, postId: postId);
        },
      );
    }

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true, // 빈 곳 눌러 키보드 닫기 — 화면 읽기에서는 화면 전체가 이름 없는 버튼 하나로 잡혔다
      child: Container(
        color: AppColors.surface,
        child: RefreshIndicator(onRefresh: _refreshAll, child: ListView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            _buildHeader(),
            if (!isHostMode)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: _ModeSwitch(
                  services: _shown == _Mode.services,
                  onChanged: (s) => setState(() => _mode = s ? _Mode.services : _Mode.requests),
                ),
              ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Column(
                key: ValueKey(_shown),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: _shown == _Mode.services ? _buildServices() : _buildRequests(),
              ),
            ),
          ],
        )),
      ),
    );
  }

  Widget _buildHeader() {
    final services = _shown == _Mode.services;
    final host = isHostMode;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 사장님 모드의 탭 이름은 "요청 보드" — 머리글도 같게 (Q304)
                Text(host ? '요청 보드' : '탐색', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -1.2)),
                const SizedBox(height: 4),
                // 요청 보드는 손님에겐 내 요청·제안을 보는 곳, 사장님에겐 손님 요청에 견적을 보내는 곳
                Text(keepWords(services ? '원하는 곳을 찾아 바로 예약해요' : host ? '손님 요청을 보고 견적을 보내요' : _mine ? '올린 조건과 도착한 제안을 한눈에' : '다른 손님은 얼마에 제안받았는지 참고해요'),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: AppColors.mid)),
              ],
            ),
          ),
          // 톡백에서 머리글("탐색 · 안내")과 한 덩어리 버튼으로 묶였다 — 따로 읽히는 버튼으로 분리. 조건 올리기는 손님 일이라 사장님 모드에선 뺀다
          if (!host) Semantics(button: true, container: true, child: GestureDetector(
            onTap: widget.onNavigateToQuote,
            child: Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(14)),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, size: 16, color: Colors.white),
                  SizedBox(width: 3),
                  Text('조건 올리기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white)),
                ],
              ),
            ),
          )),
        ],
      ),
    );
  }

  // ════════════════════════════════════════════════
  // 서비스 예약 모드
  // ════════════════════════════════════════════════
  List<Widget> _buildServices() {
    final results = _svcResults;
    final searching = _svcQuery.isNotEmpty;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
        child: _SearchField(
          controller: _svcCtrl,
          focusNode: _svcFocus,
          hint: '서비스명, 지역, 특징으로 검색',
          onChanged: (_) => setState(() {}),
          onClear: () => setState(() => _svcCtrl.clear()),
        ),
      ),
      // 검색어가 없을 때 — 인기 검색어
      if (!searching) ...[
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Text('인기 검색어', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.mid)),
        ),
        SizedBox(
          height: 32,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: _popularKeywords.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (_, i) => GestureDetector(
              onTap: () => _searchKeyword(_popularKeywords[i]),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(16)),
                child: Text('#${_popularKeywords[i]}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
              ),
            ),
          ),
        ),
      ],
      const SizedBox(height: 14),
      _CategoryChips(selected: _svcCat, onSelect: (c) => setState(() => _svcCat = c)),
      if (_regionChoices.isNotEmpty)
        _PillRow(icon: Icons.place_rounded, labels: _regionChoices, selected: _region, onSelect: (r) => setState(() => _region = r)),
      _PillRow(
        icon: Icons.groups_rounded,
        labels: [for (final n in _peopleSteps) n == 0 ? '인원 무관' : '$n명 이상'],
        selected: _minPeople == 0 ? '인원 무관' : '$_minPeople명 이상',
        onSelect: (l) => setState(() => _minPeople = int.tryParse(l.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0),
      ),
      _ResultBar(
        label: searching
            ? '‘$_svcQuery’ 결과'
            : (_region == '지역 무관' && _svcCat == '전체' && _minPeople == 0)
                ? '전체 서비스'
                : [if (_region != '지역 무관') _region, if (_svcCat != '전체') _svcCat, if (_minPeople > 0) '$_minPeople명 이상'].join(' '),
        count: results.length,
        sort: _svcSort,
        sorts: _svcSorts,
        onSort: (s) => setState(() => _svcSort = s),
      ),
      if (_loadingServices)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.primary)),
        )
      else if (_servicesFailed && kServices.isEmpty)
        ErrorView(message: '서비스를 불러오지 못했어요', onRetry: _ensureServices)
      else if (results.isEmpty)
        _NoService(
          query: _svcQuery,
          onKeyword: _searchKeyword,
          keywords: _popularKeywords,
          onRequest: widget.onNavigateToQuote,
        )
      else
        for (var i = 0; i < results.length; i++)
          TweenAnimationBuilder<double>(
            key: ValueKey('${results[i].id}-$_svcSort-$_svcCat-$_region-$_minPeople-$_svcQuery'),
            tween: Tween(begin: 0, end: 1),
            duration: Duration(milliseconds: 260 + math.min(i, 6) * 50),
            curve: Curves.easeOutCubic,
            builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 12), child: child)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: _ServiceRow(item: results[i], query: _svcQuery, onTap: () => _openService(results[i], heroTag: 'search_svc_${results[i].id}'), heroTag: 'search_svc_${results[i].id}'),
            ),
          ),
    ];
  }

  // ════════════════════════════════════════════════
  // 요청 보드 모드
  // ════════════════════════════════════════════════
  //  · 위쪽 모드 토글과 헷갈리지 않게 "내 요청 / 다른 요청"은 밑줄 탭으로
  //  · 내 요청: 요약 + 행동 버튼이 달린 카드. 요청이 많을 때만 검색·필터
  //  · 다른 요청: 검색 · 카테고리 · 정렬로 둘러보기
  List<Widget> _buildRequests() {
    final mine = kPosts.where(isMyPost).toList();
    final othersCount = kPosts.where((p) => !isMyPost(p) && acceptsBids(p)).length; // 아래 머리 수와 같게 아직 받는 요청만 (Q352)
    final items = _visible;
    final showTools = !_mine || mine.length > 3;
    final categories = ApiService.myServiceCategories();
    final matchCount = kPosts.where((p) => _matchesMyService(p, categories)).length;
    final host = isHostMode;
    return [
      if (!host) Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
        child: _BoardTabs(
          mine: _mine,
          mineCount: mine.length,
          othersCount: othersCount,
          onChanged: (v) => setState(() {
            _mineSel = v;
            _searchCtrl.clear();
            _cat = '전체';
            _matchOnly = false;
          }),
        ),
      ),
      // 맞는 요청 모아 보기는 사장님 도구 — 손님 모드의 "다른 요청"은 참고용이라 보이지 않는다 (Q312)
      if (host && categories.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: _HostMatchBanner(count: matchCount, active: _matchOnly, onTap: () => setState(() => _matchOnly = !_matchOnly)),
        ),
      if (_mine && mine.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 0), child: _Summary(mine: mine)),
      if (showTools) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: _SearchField(
            controller: _searchCtrl,
            hint: _mine ? '내 요청에서 찾기' : host ? '손님 요청 찾기 (지역·제목·내용)' : '다른 사람들의 요청 둘러보기',
            onChanged: (_) => setState(() {}),
            onClear: () => setState(() => _searchCtrl.clear()),
          ),
        ),
        // 검색한 말로 바로 키워드 알림 — 마이 > 알림 설정까지 가지 않아도 된다 (팀 테스트 11/11, 중고거래 앱의 검색 알림처럼)
        // 새 요청 키워드 알림은 사장님이 받는 알림 — 손님 모드에는 두지 않는다 (알림 설정 Q311과 같은 기준)
        if (host && _searchCtrl.text.trim().length >= 2 && _searchCtrl.text.trim().length <= 30)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            child: _KeywordAlertRow(
              keyword: _searchCtrl.text.trim(),
              added: _keywordsAdded.contains(_searchCtrl.text.trim()),
              onAdd: () => _addKeywordAlert(_searchCtrl.text.trim()),
            ),
          ),
        const SizedBox(height: 12),
        _CategoryChips(selected: _cat, onSelect: (c) => setState(() => _cat = c)),
      ],
      _ResultBar(
        label: _mine ? '진행 중인 요청' : _matchOn ? '내 서비스에 맞는 요청' : (_cat == '전체' ? '지금 올라온 요청' : '$_cat 요청'),
        // 수는 아직 받는 요청만 — 마감(이용일 지남 포함)은 목록 맨 아래에 남지만 "지금 올라온 요청 50"에 섞이면
        // 전시 날처럼 지난 글이 많을 때 열린 요청이 많아 보였다 (Q352, 11/24 운영 재생)
        count: items.where(acceptsBids).length,
        sort: _sort,
        sorts: _sorts,
        onSort: (s) => setState(() => _sort = s),
      ),
      if (items.isEmpty && kPosts.isEmpty && _retryingPosts)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.primary)),
        )
      else if (items.isEmpty && kPosts.isEmpty && _postsFailed)
        ErrorView(message: '요청 목록을 불러오지 못했어요', onRetry: _retryPosts)
      else if (items.isEmpty)
        _Empty(mine: _mine, searching: _searchCtrl.text.trim().isNotEmpty, onNew: widget.onNavigateToQuote)
      else
        ...items.map((p) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: _RequestCard(post: p, mine: isMyPost(p), onTap: () => setState(() => _selectedPost = p)),
            )),
      // 내 요청 목록 끝 — 새 요청 올리기
      if (_mine && items.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
          child: GestureDetector(
            onTap: widget.onNavigateToQuote,
            child: Container(
              height: 54,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border, width: 1.5),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_circle_outline_rounded, size: 19, color: AppColors.primary),
                  SizedBox(width: 6),
                  Text('새 조건 올리기', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.primary)),
                ],
              ),
            ),
          ),
        ),
    ];
  }
}

// ════════════════════════════════════════════════
// 공용 부품
// ════════════════════════════════════════════════

/// 서비스 예약 / 요청 보드 — 아이콘이 붙은 큰 토글
class _ModeSwitch extends StatelessWidget {
  final bool services;
  final ValueChanged<bool> onChanged;
  const _ModeSwitch({required this.services, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget tab(String label, IconData icon, bool on, bool value) => Expanded(
          child: GestureDetector(
            onTap: () => onChanged(value),
            behavior: HitTestBehavior.opaque,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 160),
                  child: Icon(icon, key: ValueKey(on), size: 18, color: on ? AppColors.primary : AppColors.light),
                ),
                const SizedBox(width: 6),
                Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: on ? AppColors.dark : AppColors.mid)),
              ],
            ),
          ),
        );
    return Container(
      height: 52,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(18)),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: services ? Alignment.centerLeft : Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [BoxShadow(color: AppColors.dark.withAlpha(22), blurRadius: 10, offset: const Offset(0, 3))],
                ),
              ),
            ),
          ),
          // 글자 줄이 토글 높이를 다 채워야 흰 손잡이와 세로 가운데가 맞는다
          Positioned.fill(
            child: Row(children: [
              tab('서비스 예약', Icons.storefront_rounded, services, true),
              tab('요청 보드', Icons.campaign_rounded, !services, false),
            ]),
          ),
        ],
      ),
    );
  }
}

/// 채워진 검색창 — 포커스되면 테두리와 그림자
class _SearchField extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  const _SearchField({required this.controller, required this.hint, required this.onChanged, required this.onClear, this.focusNode});

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  late final FocusNode _focus = widget.focusNode ?? FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focus.removeListener(_refresh);
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = _focus.hasFocus;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 52,
      padding: const EdgeInsets.only(left: 16),
      decoration: BoxDecoration(
        color: on ? AppColors.surface : AppColors.bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: on ? AppColors.primary : Colors.transparent, width: 1.5),
        boxShadow: on ? [BoxShadow(color: AppColors.primary.withAlpha(26), blurRadius: 14, offset: const Offset(0, 4))] : null,
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, color: on ? AppColors.primary : AppColors.light, size: 21),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _focus,
              onChanged: widget.onChanged,
              textInputAction: TextInputAction.search,
              cursorColor: AppColors.primary,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.dark),
              decoration: InputDecoration(
                hintText: widget.hint,
                hintStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w400, color: AppColors.light),
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          ),
          if (widget.controller.text.isNotEmpty)
            IconButton(
  tooltip: '지우기',
              splashRadius: 18,
              onPressed: widget.onClear,
              icon: const Icon(Icons.cancel_rounded, size: 19, color: AppColors.light),
            )
          else
            const SizedBox(width: 12),
        ],
      ),
    );
  }
}

class _CategoryChips extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelect;
  const _CategoryChips({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final cats = ['전체', ...kCategories.map((c) => c.name)];
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: cats.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final name = cats[i];
          final on = selected == name;
          final meta = name == '전체' ? null : catMeta(name);
          return GestureDetector(
            onTap: () => onSelect(name),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: EdgeInsets.only(left: meta == null ? 14 : 10, right: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? AppColors.dark : AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: on ? AppColors.dark : AppColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (meta != null) ...[
                    Icon(meta.icon, size: 15, color: on ? Colors.white : meta.color),
                    const SizedBox(width: 5),
                  ],
                  Text(name,
                      style: TextStyle(fontSize: 13, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: on ? Colors.white : AppColors.mid)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 결과 수 + 정렬
class _ResultBar extends StatelessWidget {
  final String label;
  final int count;
  final String sort;
  final List<String> sorts;
  final ValueChanged<String> onSort;
  const _ResultBar({required this.label, required this.count, required this.sort, required this.sorts, required this.onSort});

  @override
  Widget build(BuildContext context) {
    // 정렬 값은 그대로 두고 사장님 모드에서만 "제안"을 "견적"으로 보여 준다 (Q327: 제안=손님, 견적=사장님)
    String shown(String s) => isHostMode ? s.replaceAll('제안', '견적') : s;
    final hint = SearchPageState._sortHints[sort] == null ? null : shown(SearchPageState._sortHints[sort]!);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // 조건이 길어지면(지역·종류·인원) 글만 줄이고 개수는 항상 보이게
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.3)),
                    ),
                    Text('  $count', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.primary, letterSpacing: -0.3)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                initialValue: sort,
                onSelected: onSort,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                itemBuilder: (_) => sorts
                    .map((s) => PopupMenuItem<String>(
                          value: s,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(shown(s), style: TextStyle(fontSize: 14, fontWeight: s == sort ? FontWeight.w900 : FontWeight.w600)),
                              if (SearchPageState._sortHints[s] case final h?)
                                Text(shown(h), style: const TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ))
                    .toList(),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      const Icon(Icons.swap_vert_rounded, size: 16, color: AppColors.mid),
                      const SizedBox(width: 3),
                      Text(shown(sort), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.mid)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          // 지금 정렬이 무슨 기준인지 늘 보이게 — 특히 "추천순"
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(hint, maxLines: 2, style: const TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
    );
  }
}


// ════════════════════════════════════════════════
// 서비스 결과 카드 — 썸네일 + 정보, 검색어 강조, 찜
// ════════════════════════════════════════════════
class _ServiceRow extends StatelessWidget {
  final ServiceItem item;
  final String query;
  final VoidCallback onTap;
  final String? heroTag; // 누르면 이 사진이 서비스 상세 머리 사진으로 커지며 이어진다
  const _ServiceRow({required this.item, required this.query, required this.onTap, this.heroTag});
  Widget _heroWrap(Widget photo) => heroTag == null ? photo : Hero(tag: heroTag!, child: photo);

  Future<void> _toggleWish(BuildContext context) async {
    if (!await ApiService.toggleWish(item.id) && context.mounted) showWishFailed(context);
  }

  @override
  Widget build(BuildContext context) {
    final meta = catMeta(item.category);
    final reviews = int.tryParse(item.reviewCount) ?? 0;
    final capacity = item.options.isEmpty ? 0 : item.options.map((o) => o.capacity).reduce(math.max);
    // 사진과 정보 높이를 맞춘 고정 높이 카드 — 시스템 글씨 확대는 1.15배까지만
    final showWish = UserSession.instance.userId == null || item.hostId != UserSession.instance.userId; // 내 서비스는 찜하지 않는다 (상세의 사장님 보기와 같게)
    return MediaQuery.withClampedTextScaling(maxScaleFactor: 1.15, child: Stack(children: [GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.border),
          boxShadow: [BoxShadow(color: AppColors.dark.withAlpha(10), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        // 정보 칸은 보통 사진 높이(116)에 맞추고, 작은 폰·큰 글씨로 제목·칩이 두 줄이 되면 카드가 늘어난다
        // (전에는 116 고정이라 아래 칩·가격이 17px 잘렸다 — QA_DEVICE=small_large)
        child: IntrinsicHeight(child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 썸네일
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                width: 104,
                height: 116,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (item.imageUrl != null && item.imageUrl!.isNotEmpty)
                      _heroWrap(Image(image: ResizeImage.resizeIfNeeded(720, null, appImageProvider(item.imageUrl!)), fit: BoxFit.cover, errorBuilder: (_, _, _) => _thumb(meta)))
                    else
                      _thumb(meta),
                    if (item.tag.isNotEmpty)
                      Positioned(
                        left: 6,
                        top: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(color: AppColors.dark.withAlpha(220), borderRadius: BorderRadius.circular(6)),
                          child: Text(item.tag, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.white)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 14),
            // 정보
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 116),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(meta.icon, size: 12, color: meta.color),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text('${meta.name} · ${item.location}', maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: meta.color)),
                        ),
                        if (showWish) const SizedBox(width: 26), // 하트 자리 — 하트는 카드 구석의 48×48 터치 영역에 겹쳐 그린다(아래)
                      ],
                    ),
                    const SizedBox(height: 3),
                    _Highlight(text: item.title, query: query,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark, height: 1.3, letterSpacing: -0.3)),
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
                        if (capacity > 0) ...[
                          const Text('  ·  ', style: TextStyle(fontSize: 12, color: AppColors.light)),
                          const Icon(Icons.group_outlined, size: 13, color: AppColors.mid),
                          const SizedBox(width: 2),
                          Text('최대 $capacity명', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.mid)),
                        ],
                      ],
                    ),
                    const Spacer(),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: item.chips.take(2).map((c) => Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(6)),
                                  child: _Highlight(text: c, query: query,
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.mid)),
                                )).toList(),
                          ),
                        ),
                        Text(item.price, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.4)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        )),
      ),
    ),
      // 찜 하트: 줄 안에 두면 터치 영역이 36×20이라 조금만 빗나가도 카드(상세)가 열렸다.
      // 카드 오른쪽 위 구석에 48×48로 겹쳐 두면 카드 높이(큰 글씨에서 116)를 늘리지 않고 누르기 쉬워진다
      if (showWish)
        Positioned(
          top: 0,
          right: 0,
          child: ValueListenableBuilder<Set<String>>(
            valueListenable: wishedServiceIds,
            builder: (_, wished, _) {
              final on = wished.contains(item.id);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _toggleWish(context),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: Icon(on ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        size: 20, color: on ? AppColors.pink : AppColors.light, semanticLabel: on ? '찜 해제' : '찜하기'),
                  ),
                ),
              );
            },
          ),
        ),
    ]));
  }

  static Widget _thumb(CatMeta meta) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [meta.tint, meta.color.withAlpha(60)]),
        ),
        child: Center(child: Icon(meta.icon, size: 36, color: meta.color.withAlpha(200))),
      );
}

/// 검색어와 일치하는 부분을 파랗게 강조 (여러 단어도 각각)
class _Highlight extends StatelessWidget {
  final String text;
  final String query;
  final TextStyle style;
  const _Highlight({required this.text, required this.query, required this.style});

  @override
  Widget build(BuildContext context) {
    final words = _norm(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    // 검색어가 없을 때는 단어 단위로 줄바꿈("케이터/링"처럼 끝 글자만 떨어지지 않게). 강조할 때는 글자 위치를 써서 그대로 둔다
    if (words.isEmpty) return Text(keepWords(text), maxLines: 2, overflow: TextOverflow.ellipsis, style: style);
    final lower = _norm(text);
    final marks = List<bool>.filled(text.length, false);
    for (final w in words) {
      var from = 0;
      while (true) {
        final i = lower.indexOf(w, from);
        if (i < 0) break;
        for (var k = i; k < i + w.length && k < marks.length; k++) {
          marks[k] = true;
        }
        from = i + w.length;
      }
    }
    final spans = <TextSpan>[];
    var start = 0;
    for (var i = 1; i <= text.length; i++) {
      if (i == text.length || marks[i] != marks[start]) {
        spans.add(TextSpan(
          text: text.substring(start, i),
          style: marks[start] ? const TextStyle(color: AppColors.primary, backgroundColor: Color(0x1F2B50FF)) : null,
        ));
        start = i;
      }
    }
    return Text.rich(TextSpan(children: spans), maxLines: 2, overflow: TextOverflow.ellipsis, style: style);
  }
}

/// 검색 결과 없음 — 다른 검색어 제안 + 역매칭(조건 올리기)으로 연결
class _NoService extends StatelessWidget {
  final String query;
  final List<String> keywords;
  final ValueChanged<String> onKeyword;
  final VoidCallback onRequest;
  const _NoService({required this.query, required this.keywords, required this.onKeyword, required this.onRequest});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(24)),
            child: const Icon(Icons.search_off_rounded, size: 34, color: AppColors.primary),
          ),
          const SizedBox(height: 16),
          Text(query.isEmpty ? '아직 등록된 서비스가 없어요' : '‘$query’에 맞는 곳이 없어요',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.4)),
          const SizedBox(height: 6),
          const Text('다른 검색어로 찾아보거나,\n조건을 올리면 사장님들이 먼저 제안해요',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: AppColors.mid, height: 1.5)),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: keywords.take(5).map((k) => GestureDetector(
                  onTap: () => onKeyword(k),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(16)),
                    child: Text('#$k', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.mid)),
                  ),
                )).toList(),
          ),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: onRequest,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: AppColors.dark, borderRadius: BorderRadius.circular(18)),
              child: const Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('원하는 곳이 없다면', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFFFE08A))),
                        SizedBox(height: 3),
                        Text('조건 올리고 제안 받기', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white)),
                      ],
                    ),
                  ),
                  Icon(Icons.arrow_forward_rounded, color: Colors.white),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════
// 요청 보드 부품
// ════════════════════════════════════════════════

/// 내 요청 / 다른 요청 — 위쪽 모드 토글과 위계를 나누기 위해 밑줄 탭으로
class _BoardTabs extends StatelessWidget {
  final bool mine;
  final int mineCount;
  final int othersCount;
  final ValueChanged<bool> onChanged;
  const _BoardTabs({required this.mine, required this.mineCount, required this.othersCount, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget tab(String text, int count, bool on, bool value) => Expanded(
          child: GestureDetector(
            onTap: () => onChanged(value),
            behavior: HitTestBehavior.opaque,
            child: SizedBox(
              height: 44,
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(text, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: on ? AppColors.dark : AppColors.light)),
                    const SizedBox(width: 6),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                      decoration: BoxDecoration(color: on ? AppColors.primary : AppColors.bg, borderRadius: BorderRadius.circular(10)),
                      child: Text('$count',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: on ? Colors.white : AppColors.light)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
    return Column(
      children: [
        Row(children: [tab('내 요청', mineCount, mine, true), tab('다른 요청', othersCount, !mine, false)]),
        // 밑줄 — 바닥 선 위로 선택된 쪽에 굵은 선이 미끄러진다
        SizedBox(
          height: 3,
          child: Stack(
            children: [
              Positioned(left: 0, right: 0, bottom: 0, child: Container(height: 1, color: AppColors.border)),
              AnimatedAlign(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
                child: FractionallySizedBox(
                  widthFactor: 0.5,
                  child: Container(
                    height: 3,
                    decoration: BoxDecoration(color: AppColors.dark, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 내 요청 요약 — 받은 제안 / 최저 제안가 / 예산 대비
class _Summary extends StatelessWidget {
  final List<PostData> mine;
  const _Summary({required this.mine});

  @override
  Widget build(BuildContext context) {
    final total = mine.fold<int>(0, (a, p) => a + bidCountOf(p));
    var lowest = 0;
    var bestSaved = 0;
    for (final p in mine) {
      final b = parseWon(p.budget);
      final l = lowestBidOf(p);
      if (l > 0 && (lowest == 0 || l < lowest)) lowest = l;
      if (b > 0 && l > 0 && l < b) {
        final sv = ((b - l) * 100 / b).round();
        if (sv > bestSaved) bestSaved = sv;
      }
    }
    Widget stat(String label, String value, Color color) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(16)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.mid)),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: color, letterSpacing: -0.4)),
                ),
              ],
            ),
          ),
        );
    return Row(
      children: [
        stat('받은 제안', '$total개', AppColors.primary),
        const SizedBox(width: 8),
        stat('최저 제안가', lowest > 0 ? wonShort(lowest) : '-', AppColors.dark),
        const SizedBox(width: 8),
        stat('예산 대비', bestSaved > 0 ? '-$bestSaved%' : '-', AppColors.successGreen),
      ],
    );
  }
}

class _RequestCard extends StatelessWidget {
  final PostData post;
  final bool mine;
  final VoidCallback onTap;
  const _RequestCard({required this.post, required this.mine, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final meta = catMeta(post.cat);
    final bids = bidCountOf(post);
    final budget = parseWon(post.budget);
    final low = lowestBidOf(post);
    final left = daysLeftOf(post);
    final closed = !post.isOpen || (left != null && left < 0);
    final urgent = !closed && left != null && left <= 3;
    final dday = post.isCompleted || closed ? closedLabel(post) : (left == null ? null : (left == 0 ? 'D-DAY' : 'D-$left'));
    final highlight = mine && bids > 0 && !closed;
    // 제안을 수락한 내 요청은 끝난 게 아니라 예약·결제가 남았다 — 전에는 마감 글처럼 흐려지고 다음 행동이 없어
    // 수락 뒤 "나중에"를 누른 손님이 결제로 갈 길을 잃었다 (Q290)
    final accepted = mine && !post.isCompleted && post.bids.any((b) => b.status == 'ACCEPTED');

    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: closed && !accepted ? 0.55 : 1,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: highlight ? AppColors.primary : AppColors.border, width: highlight ? 2 : 1),
            boxShadow: [BoxShadow(color: AppColors.dark.withAlpha(12), blurRadius: 16, offset: const Offset(0, 6))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: meta.tint, borderRadius: BorderRadius.circular(14)),
                    child: Icon(meta.icon, size: 22, color: meta.color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // D-day는 카테고리 줄 오른쪽에 — 제목이 폭을 다 쓰도록
                        Row(
                          children: [
                            Text(meta.name, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: meta.color)),
                            const Spacer(),
                            if (dday != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: urgent ? AppColors.orangeBg : AppColors.bg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(dday,
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: urgent ? AppColors.orange : AppColors.mid)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(post.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark, height: 1.3, letterSpacing: -0.3)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  _meta(Icons.place_outlined, post.loc),
                  _meta(Icons.group_outlined, post.count),
                  _meta(Icons.payments_outlined, post.budget),
                  if (post.schedule != null) _meta(Icons.event_outlined, post.schedule!.split(' ').first),
                ],
              ),
              const SizedBox(height: 14),
              _Offers(bids: bids, low: low, budget: budget, mine: mine, isHost: ApiService.myServiceCategories().contains(post.cat), closed: closed),
              // 다음 행동 — 내 요청에만. 다른 요청은 카드 자체를 눌러 둘러본다
              if (mine && (!closed || accepted)) ...[
                const SizedBox(height: 12),
                Container(
                  height: 46,
                  decoration: BoxDecoration(
                    color: bids > 0 ? AppColors.primary : AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: bids > 0 ? null : Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        accepted ? '예약·결제 확인하기' : bids > 0 ? '제안 $bids개 비교하고 고르기' : '요청 내용 보기',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: bids > 0 ? Colors.white : AppColors.dark),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.chevron_right_rounded, size: 18, color: bids > 0 ? Colors.white : AppColors.mid),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _meta(IconData icon, String text) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.light),
          const SizedBox(width: 3),
          Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.mid))),
        ],
      );
}

/// 제안 현황 — 제안이 있으면 최저가와 예산 게이지, 없으면 기다리는 중
class _Offers extends StatelessWidget {
  final int bids;
  final int low;
  final int budget;
  final bool mine;
  final bool isHost; // 이 카테고리 서비스가 있는 사장님 — 손님에게 할 수 없는 "제안 보내기"를 권하지 않는다
  final bool closed; // 이용일이 지났거나 마감 — "첫 제안을 보내보세요"를 권하지 않는다
  const _Offers({required this.bids, required this.low, required this.budget, this.mine = false, this.isHost = false, this.closed = false});

  @override
  Widget build(BuildContext context) {
    // 요청 보드 카드를 가볍게 — 제안이 없다는 말에 큰 회색 상자를 쓰면 한 화면에 카드가 두세 개밖에 안 들어갔다 (팀 테스트 11/11 "터분함")
    if (bids == 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        child: Row(
          children: [
            mine && !closed
                ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.8, color: AppColors.light))
                : const Icon(Icons.hourglass_empty_rounded, size: 14, color: AppColors.light),
            const SizedBox(width: 8),
            Expanded(child: Text(closed ? '제안 없이 마감됐어요' : mine ? '사장님들이 제안을 준비하고 있어요' : isHostMode ? '아직 견적이 없어요 · 첫 견적을 보내보세요' : isHost ? '아직 제안이 없어요 · 첫 제안을 보내보세요' : '아직 제안이 없어요',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid))),
          ],
        ),
      );
    }
    // 남의 요청은 "제안 몇 개 · 최저 얼마"만 한 줄로 — 예산 막대는 내 요청에서 비교할 때 쓴다
    if (!mine) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(12)),
        child: Row(
          children: [
            Text(isHostMode ? '견적 $bids개' : '제안 $bids개', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.primary)), // 사장님 모드는 "견적" — Q327
            const Spacer(),
            if (low > 0) ...[
              const Text('최저 ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
              Text(won(low), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.dark)),
            ],
          ],
        ),
      );
    }
    final hasBudget = budget > 0 && low > 0;
    final ratio = hasBudget ? (low / budget).clamp(0.0, 1.0).toDouble() : 0.0;
    final saved = hasBudget && low < budget ? ((budget - low) * 100 / budget).round() : 0;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
      decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(isHostMode && !mine ? '견적 $bids개' : '제안 $bids개', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.primary)),
              const Spacer(),
              if (low > 0) ...[
                const Text('최저 ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
                Text(won(low), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
              ],
            ],
          ),
          if (hasBudget) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Stack(
                children: [
                  Container(height: 6, color: Colors.white),
                  FractionallySizedBox(
                    widthFactor: ratio,
                    child: Container(
                      height: 6,
                      decoration: const BoxDecoration(gradient: LinearGradient(colors: [AppColors.primary, AppColors.purple2])),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            // 보통은 한 줄 양 끝, 아주 큰 글씨로 모자라면 예산이 다음 줄로 (전에는 오른쪽으로 넘쳤다)
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                children: [
                  Text(saved > 0 ? '예산보다 $saved% 저렴해요' : '예산 수준이에요',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: saved > 0 ? AppColors.successGreen : AppColors.mid)),
                  Text('예산 ${wonShort(budget)}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.mid)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final bool mine;
  final bool searching;
  final VoidCallback onNew;
  const _Empty({required this.mine, required this.searching, required this.onNew});

  @override
  Widget build(BuildContext context) {
    final icon = searching ? Icons.search_off_rounded : (mine ? Icons.edit_note_rounded : Icons.inbox_rounded);
    final title = searching ? '검색 결과가 없어요' : (mine ? '아직 올린 요청이 없어요' : '조건에 맞는 요청이 없어요');
    final sub = searching ? '다른 단어로 찾아보세요' : (mine ? '조건만 올리면 사장님들이 먼저 가격을 보내드려요' : '다른 카테고리를 골라보세요');
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 36, 20, 0),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(24)),
            child: Icon(icon, size: 34, color: AppColors.primary),
          ),
          const SizedBox(height: 16),
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.dark)),
          const SizedBox(height: 6),
          Text(sub, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: AppColors.mid)),
          if (mine && !searching) ...[
            const SizedBox(height: 18),
            GestureDetector(
              onTap: onNew,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(14)),
                child: const Text('조건 올리기', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 호스트용 — 내 서비스 카테고리의 새 요청을 모아 본다. 역매칭에서 호스트가 움직이는 시작점
class _HostMatchBanner extends StatelessWidget {
  final int count;
  final bool active;
  final VoidCallback onTap;
  const _HostMatchBanner({required this.count, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: active ? AppColors.primary : AppColors.primary3,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(Icons.storefront_rounded, size: 18, color: active ? Colors.white : AppColors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '내 서비스에 맞는 요청 $count건',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: active ? Colors.white : AppColors.primary),
              ),
            ),
            Text(active ? '전체 보기' : '모아 보기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: active ? Colors.white : AppColors.primary)),
          ],
        ),
      ),
    );
  }
}

/// 조건 버튼 한 줄 — 지역(어디서), 인원(몇 명 받는 곳)
class _PillRow extends StatelessWidget {
  final IconData icon;
  final List<String> labels;
  final String selected;
  final ValueChanged<String> onSelect;
  const _PillRow({required this.icon, required this.labels, required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppColors.mid),
          const SizedBox(width: 6),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final n in labels)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: GestureDetector(
                        onTap: () => onSelect(n),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: selected == n ? AppColors.dark : AppColors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: selected == n ? AppColors.dark : AppColors.border),
                          ),
                          child: Text(
                            n,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: selected == n ? Colors.white : AppColors.mid),
                          ),
                        ),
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
}

/// 검색어로 키워드 알림 켜기 — "‘바베큐’ 새 요청 알림 받기"
class _KeywordAlertRow extends StatelessWidget {
  final String keyword;
  final bool added;
  final VoidCallback onAdd;
  const _KeywordAlertRow({required this.keyword, required this.added, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Icon(added ? Icons.notifications_active_rounded : Icons.notifications_none_rounded, size: 18, color: AppColors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            added ? '‘$keyword’ 새 요청 알림을 받고 있어요' : '‘$keyword’ 들어간 새 요청이 오면 알려드릴까요?',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.dark),
          ),
        ),
        if (!added)
          TextButton(
            onPressed: onAdd,
            child: const Text('알림 받기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: AppColors.primary)),
          )
        else
          const SizedBox(height: 40),
      ]),
    );
  }
}
