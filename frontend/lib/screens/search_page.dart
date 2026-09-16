import 'package:flutter/material.dart';
import 'dart:async';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';
import 'service_detail_page.dart';
import 'main_page.dart';
import 'post_detail_page.dart';

class SearchPage extends StatefulWidget {
  final VoidCallback onNavigateToQuote;
  final void Function(String hostName)? onNavigateToChat; // ✅ 채팅 탭 + 호스트명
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

class SearchPageState extends State<SearchPage> with AutomaticKeepAliveClientMixin {
  late String _selectedCat;
  String _mode = 'services'; // ✅ 'services' 즉시예약 / 'posts' 견적요청
  String _selectedSort = '인기순';
  final _searchController = TextEditingController();
  bool _isSearchFocused = false;
  ServiceItem? _selectedDetail;
  PostData? _selectedPost;
  bool _isLoading = false;
  String? _errorMsg;
  Timer? _debounce;
  List<ServiceItem> _cachedFiltered = [];
  int _visibleCount = 10;
  final ScrollController _listScrollController = ScrollController();

  // ✅ 최근 검색어 히스토리 (세션 내 유지)
  final List<String> _searchHistory = [];
  static const int _maxHistory = 8;

  void _addToHistory(String query) {
    if (query.trim().isEmpty) return;
    _searchHistory.remove(query); // 중복 제거
    _searchHistory.insert(0, query); // 최신 순
    if (_searchHistory.length > _maxHistory) _searchHistory.removeLast();
  }

  void _submitSearch(String query) {
    final q = query.trim();
    if (q.isEmpty) return;
    _addToHistory(q);
    setState(() {
      _cachedFiltered = _computeFiltered();
      _visibleCount = 10;
      _isSearchFocused = false;
    });
    FocusScope.of(context).unfocus();
  }

  @override
  void initState() {
    super.initState();
    _selectedCat = widget.initialCategory;
    if (widget.initialQuery.isNotEmpty) {
      _searchController.text = widget.initialQuery;
    }
    _cachedFiltered = _computeFiltered();
    // ✅ 무한스크롤 — 스크롤 끝 도달 시 추가 로드
    _listScrollController.addListener(() {
      if (_listScrollController.position.pixels >=
          _listScrollController.position.maxScrollExtent - 200) {
        if (_visibleCount < _cachedFiltered.length) {
          setState(() => _visibleCount = (_visibleCount + 10).clamp(0, _cachedFiltered.length));
        }
      }
    });
    // 🔄 실제 연동 시 주석 해제:
    // _fetchData(); // ← 이 한 줄만 활성화하면 로딩→fetch→에러 전체 동작
    _searchController.addListener(_onSearchChanged); // ✅ 디바운스 리스너
      _fetchData(); 
  }

  void _onSearchChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() { _cachedFiltered = _computeFiltered(); _visibleCount = 10; });
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _listScrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(SearchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final catChanged = oldWidget.initialCategory != widget.initialCategory;
    final queryChanged = oldWidget.initialQuery != widget.initialQuery && widget.initialQuery.isNotEmpty;
    if (catChanged || queryChanged) {
      // ✅ setState 한 번만 — rebuild 2회 → 1회
      setState(() {
        if (catChanged) _selectedCat = widget.initialCategory;
        if (queryChanged) _searchController.text = widget.initialQuery;
        _cachedFiltered = _computeFiltered();
      });
    }
  }

  // ✅ GlobalKey로 외부에서 직접 호출 가능한 public 메서드
  // _MainNavigationScreenState._navigateToSearchWithCategory → 이 메서드 경유
  // → _pages getter setState 없이 SearchPage State만 업데이트
  void updateCategory(String category, {String query = '', String? mode}) {
    setState(() {
      _selectedCat = category;
      if (query.isNotEmpty) _searchController.text = query;
      if (mode != null) _mode = mode;
      _cachedFiltered = _computeFiltered();
      _visibleCount = 10;
    });
  }

  static const List<String> _categories = ['전체', '숙소', '버스', '장비', '케이터링', '액티비티', '포토'];
  static const List<String> _sortOptions = ['인기순', '최신순', '평점순', '낮은가격순'];

  // ✅ getter → 메서드로 변환 (캐시 활용)
  // ✅ 백엔드 연동 포인트 — 실제 데이터 fetch
  Future<void> _fetchData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([ApiService.fetchServices(), ApiService.fetchPosts()]);
      if (!mounted) return;
      setState(() {
        kServices
          ..clear()
          ..addAll(results[0] as List<ServiceItem>);
        kPosts
          ..clear()
          ..addAll(results[1] as List<PostData>);
        _isLoading = false;
        _cachedFiltered = _computeFiltered();
      });
    } catch (e) {
      if (mounted) setState(() { _isLoading = false; _errorMsg = '서비스를 불러오지 못했어요'; });
    }
  }

  List<PostData> get _filteredPosts {
    final q = _searchController.text.trim().toLowerCase();
    return kPosts.where((p) {
      final catMatch = _selectedCat == '전체' || p.cat == _selectedCat;
      final queryMatch = q.isEmpty ||
        p.title.toLowerCase().contains(q) ||
        p.cat.toLowerCase().contains(q) ||
        p.loc.toLowerCase().contains(q);
      return catMatch && queryMatch;
    }).toList();
  }

  List<ServiceItem> _computeFiltered() {
    final q = _searchController.text.trim().toLowerCase();
    var list = kServices.where((s) {
      final catMatch = _selectedCat == '전체' || s.category == _selectedCat;
      final queryMatch = q.isEmpty || s.title.toLowerCase().contains(q) || s.location.toLowerCase().contains(q);
      return catMatch && queryMatch;
    }).toList();
    switch (_selectedSort) {
      case '평점순':
        list.sort((a, b) => (double.tryParse(b.score) ?? 0).compareTo(double.tryParse(a.score) ?? 0));
      case '낮은가격순':
        list.sort((a, b) {
          final pa = int.tryParse(a.price.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
          final pb = int.tryParse(b.price.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
          return pa.compareTo(pb);
        });
      case '최신순':
        // 🔄 실제: 등록일 기준 정렬 (list.sort((a,b) => b.createdAt.compareTo(a.createdAt)))
        list = list.reversed.toList();
      default:
        list.sort((a, b) => (int.tryParse(b.reviewCount) ?? 0).compareTo(int.tryParse(a.reviewCount) ?? 0));
    }
    return list;
  }

  @override
  bool get wantKeepAlive => true; // ✅ 탭 전환 시 상태 유지
  @override
  Widget build(BuildContext context) {
    super.build(context);
    // ✅ 상세 페이지 진입 분기
    if (_selectedDetail != null) {
      return ServiceDetailPage(
        item: _selectedDetail!,
        onBack: () => setState(() => _selectedDetail = null),
        onRequestQuote: () {
          setState(() => _selectedDetail = null);
          widget.onNavigateToQuote(); // ✅ _pushQuotePage 사용 — onSuccess 포함
        },
        onNavigateToChat: widget.onNavigateToChat,
      );
    }
    // ✅ 탐색 게시글 상세 분기
    if (_selectedPost != null) {
      return PostDetailPage(
        post: _selectedPost!,
        onBack: () => setState(() => _selectedPost = null),
        onNavigateToQuote: () {
          setState(() => _selectedPost = null);
          widget.onNavigateToQuote(); // ✅ _pushQuotePage — onSuccess 포함
        },
        onNavigateToChat: widget.onNavigateToChat,
      );
    }
    final items = _cachedFiltered;
    final posts = _filteredPosts;
    // ✅ 로딩 중 스켈레톤 표시
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: ListView.builder(
            padding: const EdgeInsets.all(18),
            itemCount: 5,
            itemBuilder: (_, _) => const ServiceCardSkeleton(),
          ),
        ),
      );
    }
    // ✅ 에러 상태
    if (_errorMsg != null) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: ErrorView(
          message: _errorMsg!,
          onRetry: () => setState(() { _errorMsg = null; _cachedFiltered = _computeFiltered(); }),
        ),
      );
    }
    return Scaffold(
      backgroundColor: AppColors.bg,
      floatingActionButton: (_selectedDetail != null || _selectedPost != null) ? null
        : FloatingActionButton.extended(
          onPressed: widget.onNavigateToQuote,
          backgroundColor: AppColors.primary,
          elevation: 3,
          icon: const Icon(Icons.edit_note_rounded, color: Colors.white, size: 20),
          label: const Text('견적 요청', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
        ),
      body: SafeArea(
        child: Column(
          children: [
            // ── 상단 검색바 ──────────────────────────
            Container(
              color: AppColors.surface,
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('탐색', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(10)),
                        child: Row(
                          children: [
                            const Icon(Icons.tune_rounded, size: 14, color: AppColors.primary),
                            const SizedBox(width: 4),
                            DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: _selectedSort,
                                isDense: true,
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.primary, fontFamily: 'Nunito'),
                                icon: const Icon(Icons.keyboard_arrow_down, size: 14, color: AppColors.primary),
                                items: _sortOptions.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                                onChanged: (v) => setState(() { _selectedSort = v!; _cachedFiltered = _computeFiltered(); _visibleCount = 10; }),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // 검색 입력창
                  Focus(
                    onFocusChange: (v) => setState(() => _isSearchFocused = v),
                    child: Container(
                      height: 46,
                      decoration: BoxDecoration(
                        color: AppColors.bg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _isSearchFocused ? AppColors.primary : AppColors.border,
                          width: _isSearchFocused ? 2 : 1.5,
                        ),
                      ),
                      child: Row(
                        children: [
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 13),
                            child: Icon(Icons.search_rounded, color: AppColors.light, size: 20),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              style: const TextStyle(fontSize: 13, color: AppColors.dark, fontWeight: FontWeight.w600),
                              decoration: const InputDecoration(
                                hintText: '숙소, 지역, 서비스명 검색',
                                hintStyle: TextStyle(fontSize: 13, color: AppColors.light, fontWeight: FontWeight.w500),
                                border: InputBorder.none,
                                isDense: true,
                              ),
                              onSubmitted: _submitSearch, // ✅ 히스토리 저장
                              textInputAction: TextInputAction.search,
                            ),
                          ),
                          if (_searchController.text.isNotEmpty)
                            GestureDetector(
                              onTap: () { _searchController.clear(); setState(() { _cachedFiltered = _computeFiltered(); _visibleCount = 10; }); },
                              child: const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 12),
                                child: Icon(Icons.cancel, color: AppColors.light, size: 18),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  // ✅ 최근 검색어 — 포커스 중이고 입력 없을 때만 표시
                  if (_isSearchFocused && _searchController.text.isEmpty && _searchHistory.isNotEmpty)
                    Container(
                      color: AppColors.surface,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('최근 검색어', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.mid, letterSpacing: 0.2)),
                                GestureDetector(
                                  onTap: () => setState(() => _searchHistory.clear()),
                                  child: const Text('전체 삭제', style: TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w700)),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _searchHistory.map((h) => GestureDetector(
                              onTap: () {
                                _searchController.text = h;
                                _submitSearch(h);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: AppColors.bg,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: AppColors.border, width: 1.5),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.history_rounded, size: 12, color: AppColors.light),
                                    const SizedBox(width: 5),
                                    Text(h, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.dark)),
                                    const SizedBox(width: 6),
                                    GestureDetector(
                                      onTap: () => setState(() => _searchHistory.remove(h)),
                                      child: const Icon(Icons.close, size: 12, color: AppColors.light),
                                    ),
                                  ],
                                ),
                              ),
                            )).toList(),
                            ), // Wrap
                          ), // Padding
                          const SizedBox(height: 8),
                          Container(height: 1, color: AppColors.border),
                        ],
                      ),
                    ),
                ],
              ),
            ),

            // ── 즉시예약 / 견적요청 모드 전환 ──────────
            Container(
              color: AppColors.surface,
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    Expanded(child: _buildModeTab('services', '즉시예약', Icons.bolt_rounded)),
                    Expanded(child: _buildModeTab('posts', '견적요청', Icons.edit_note_rounded)),
                  ],
                ),
              ),
            ),
            Container(height: 1, color: AppColors.border),

            // ── 카테고리 탭 ──────────────────────────
            Container(
              color: AppColors.surface,
              child: Column(
                children: [
                  SizedBox(
                    height: 44,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      itemCount: _categories.length,
                      itemBuilder: (ctx, i) {
                        final cat = _categories[i];
                        final isSelected = _selectedCat == cat;
                        return GestureDetector(
                          onTap: () => setState(() { _selectedCat = cat; _cachedFiltered = _computeFiltered(); _visibleCount = 10; }),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            margin: const EdgeInsets.only(right: 6, top: 6, bottom: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: isSelected ? AppColors.primary : AppColors.bg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSelected ? AppColors.primary : AppColors.border,
                                width: 1.5,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                cat,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: isSelected ? Colors.white : AppColors.mid,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  Container(height: 1, color: AppColors.border),
                ],
              ),
            ),

            // ── 결과 카운트 ──────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  RichText(
                    text: TextSpan(
                      style: const TextStyle(fontFamily: 'Nunito'),
                      children: [
                        TextSpan(
                          text: '${_mode == 'services' ? items.length : posts.length}',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.primary),
                        ),
                        TextSpan(
                          text: '${_mode == 'services' ? '개의 서비스' : '개의 게시글'}${_selectedCat != '전체' ? ' · $_selectedCat' : ''}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.mid),
                        ),
                      ],
                    ),
                  ),
                  if (_searchController.text.isNotEmpty)
                    GestureDetector(
                      onTap: () { _searchController.clear(); setState(() { _cachedFiltered = _computeFiltered(); _visibleCount = 10; }); },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.primary.withAlpha(51))),
                        child: Row(
                          children: [
                            const Icon(Icons.search_rounded, size: 12, color: AppColors.primary),
                            const SizedBox(width: 4),
                            Text('"${_searchController.text}"', style: const TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w700)),
                            const SizedBox(width: 4),
                            const Icon(Icons.close, size: 12, color: AppColors.primary),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // ── 즉시예약(서비스) 또는 견적요청(게시글) 리스트 ──
            Expanded(
              child: GestureDetector(
                onTap: () => FocusScope.of(context).unfocus(),
                behavior: HitTestBehavior.translucent,
                child: RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () async {
                    await _fetchData();
                    if (mounted) setState(() => _visibleCount = 10);
                  },
                  child: _mode == 'services'
                    ? (items.isEmpty
                      ? CustomScrollView( // ✅ RefreshIndicator 동작하려면 스크롤 가능해야 함
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [SliverFillRemaining(child: _buildEmpty())],
                        )
                      : CustomScrollView(
                          controller: _listScrollController, // ✅ 무한스크롤
                          physics: const BouncingScrollPhysics(),
                          slivers: [
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                              sliver: SliverList(
                                delegate: SliverChildBuilderDelegate(
                                  (ctx, i) => _buildServiceCard(items[i]),
                                  childCount: _visibleCount.clamp(0, items.length),
                                ),
                              ),
                            ),
                          ],
                        ))
                    : (posts.isEmpty
                      ? CustomScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [SliverFillRemaining(child: _buildEmpty())],
                        )
                      : CustomScrollView(
                          physics: const BouncingScrollPhysics(),
                          slivers: [
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(0, 0, 0, 24),
                              sliver: SliverList(
                                delegate: SliverChildBuilderDelegate(
                                  (ctx, i) => PostItem(
                                    postId: posts[i].id,
                                    title: posts[i].title,
                                    cat: '${posts[i].catEmoji} ${posts[i].cat}',
                                    loc: '📍 ${posts[i].loc}',
                                    count: '👥 ${posts[i].count}',
                                    budget: '💰 ${posts[i].budget}',
                                    bidCount: posts[i].bidCount,
                                    onTap: () => setState(() => _selectedPost = posts[i]),
                                  ),
                                  childCount: posts.length,
                                ),
                              ),
                            ),
                          ],
                        )),
                ), // RefreshIndicator
              ),
            ),
          ],
        ),
      ),
    );
  }
  Widget _buildModeTab(String mode, String label, IconData icon) {
    final isSelected = _mode == mode;
    return GestureDetector(
      onTap: () => setState(() { _mode = mode; _visibleCount = 10; }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: isSelected ? [BoxShadow(color: AppColors.border.withAlpha(150), blurRadius: 4, offset: const Offset(0, 1))] : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: isSelected ? AppColors.primary : AppColors.light),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: isSelected ? AppColors.primary : AppColors.mid)),
          ],
        ),
      ),
    );
  }

  Widget _buildServiceCard(ServiceItem item) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _selectedDetail = item),
        borderRadius: BorderRadius.circular(18),
        child: Row(
          children: [
            // 좌측 컬러 썸네일
            Hero(
              tag: 'service_thumb_${item.id}',
              child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: item.cardColor,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                ),
                image: item.imageUrl != null
                  ? DecorationImage(image: NetworkImage(item.imageUrl!), fit: BoxFit.cover)
                  : null,
              ),
              child: Stack(
              children: [
                if (item.imageUrl == null) Center(child: Icon(item.icon, size: 34, color: item.tagColor.withAlpha(153))),
                Positioned(
                  top: 8, left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: item.tagColor, borderRadius: BorderRadius.circular(6)),
                    child: Text(item.tag, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ), // Container
          ), // Hero
          // 우측 콘텐츠
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(item.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      _WishButton(itemId: item.id), // ✅ 찜 토글 시 카드 전체 rebuild 방지
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.location_on_rounded, size: 11, color: AppColors.light),
                      const SizedBox(width: 2),
                      Text(item.location, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 4, runSpacing: 4,
                    children: item.chips.map((c) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(6), border: Border.all(color: AppColors.border)),
                      child: Text(c, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppColors.mid)),
                    )).toList(),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(item.price, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.primary)),
                      Row(
                        children: [
                          const Icon(Icons.star_rounded, size: 13, color: AppColors.yellow),
                          const SizedBox(width: 2),
                          Text(item.score, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.dark)),
                          Text(' (${item.reviewCount})', style: const TextStyle(fontSize: 10, color: AppColors.light, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ], // Row children
      ), // Row
      ), // InkWell
    ); // Container
  }

  Widget _buildEmpty() {
    final hasQuery = _searchController.text.trim().isNotEmpty;
    final isCatFiltered = _selectedCat != '전체';
    final icon = hasQuery ? Icons.search_off_rounded : Icons.explore_outlined;
    final title = hasQuery
        ? '검색 결과가 없어요'
        : isCatFiltered ? '$_selectedCat 서비스가 없어요' : '서비스를 탐색해보세요';
    final sub = hasQuery
        ? "'${_searchController.text.trim()}' 결과가 없어요\n다른 검색어나 카테고리를 시도해보세요"
        : isCatFiltered
            ? '$_selectedCat 카테고리 서비스를 준비 중이에요\n다른 카테고리를 탐색해보세요'
            : '위 검색창에서 숙소, 버스, 장비 등\n원하는 서비스를 검색해보세요';
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72, height: 72,
            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.border, width: 1.5)),
            child: Icon(icon, size: 32, color: AppColors.light),
          ),
          const SizedBox(height: 16),
          Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.dark)),
          const SizedBox(height: 6),
          Text(sub, textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600, height: 1.5)),
        ],
      ),
    );
  }
} // _SearchPageState



// 홈 스켈레톤 — 추천 숙소 카드
class HomeStayCardSkeleton extends StatelessWidget {
  const HomeStayCardSkeleton({super.key});
  @override
  Widget build(BuildContext context) => Container(
    width: 152,
    margin: const EdgeInsets.only(left: 8, right: 4),
    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border, width: 1.5)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SkeletonBox(width: 152, height: 90, radius: 0),
        Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(width: 100, height: 12),
              const SizedBox(height: 6),
              SkeletonBox(width: 70, height: 10),
              const SizedBox(height: 6),
              SkeletonBox(width: 60, height: 14),
            ],
          ),
        ),
      ],
    ),
  );
}

// 홈 게시글 카드 스켈레톤
class HomePostCardSkeleton extends StatelessWidget {
  const HomePostCardSkeleton({super.key});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border, width: 1.5)),
    child: Row(
      children: [
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkeletonBox(width: double.infinity, height: 13),
            const SizedBox(height: 8),
            Row(children: [SkeletonBox(width: 60, height: 10), const SizedBox(width: 8), SkeletonBox(width: 60, height: 10)]),
            const SizedBox(height: 8),
            SkeletonBox(width: 80, height: 22, radius: 8),
          ],
        )),
        const SizedBox(width: 12),
        SkeletonBox(width: 36, height: 50, radius: 10),
      ],
    ),
  );
}



// ── 찜 버튼 (서비스 카드용) — 찜 토글 시 카드 전체 rebuild 방지
class _WishButton extends StatelessWidget {
  final String itemId;
  const _WishButton({required this.itemId});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Set<String>>(
      valueListenable: wishedServiceIds,
      builder: (_, wished, _) {
        final isWished = wished.contains(itemId);
        return GestureDetector(
          onTap: () {
            final next = Set<String>.from(wishedServiceIds.value);
            if (isWished) {
              next.remove(itemId);
              ApiService.removeWish(itemId);
            } else {
              next.add(itemId);
              ApiService.addWish(itemId);
            }
            wishedServiceIds.value = next;
          },
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Icon(
                isWished ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                key: ValueKey(isWished),
                size: 20,
                color: isWished ? AppColors.pink : AppColors.light,
              ),
            ),
          ),
        );
      },
    );
  }
}


// ════════════════════════════════════════════════
// AI픽 매칭 페이지 (AiPickPage)
// ════════════════════════════════════════════════

