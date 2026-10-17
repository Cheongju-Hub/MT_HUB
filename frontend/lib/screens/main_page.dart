import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/reverse_data.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';
import 'ai_pick_page.dart' show aiPickDraft;
import 'category_page.dart';
import 'notification_page.dart';
import 'post_detail_page.dart';

// ════════════════════════════════════════════════
// 홈 — 상단바 → 히어로(카테고리 + 검색) → 카테고리 → 추천 ○○
//      → 역매칭 배너 → 최근 모집 중인 게시글
//  · 히어로에서 고른 카테고리 하나가 카테고리 줄 · 추천 목록을 함께 움직인다
//  · 검색창에 적은 문장은 AI 픽으로 넘어가 이어서 매칭된다
// ════════════════════════════════════════════════
class MainPage extends StatefulWidget {
  final void Function(String? category) onRequestQuote; // null이면 카테고리 선택 시트
  final VoidCallback onNavigateToSearch;
  final VoidCallback onNavigateToAiPick;
  final VoidCallback onNavigateToMyPage;
  final void Function(String hostName)? onNavigateToChat;
  const MainPage({
    super.key,
    required this.onRequestQuote,
    required this.onNavigateToSearch,
    required this.onNavigateToAiPick,
    required this.onNavigateToMyPage,
    this.onNavigateToChat,
  });

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  String _selectedCategory = kCategories.first.name;
  bool _showNotifications = false;
  PostData? _selectedPost;
  final _searchController = TextEditingController();
  int get _notifUnread => kNotifs.where((n) => !n.isRead && !mutedNotiTypes.contains(n.type)).length;

  void _onRevision() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    postsRevision.addListener(_onRevision);
    _fetchHomeData();
  }

  @override
  void dispose() {
    postsRevision.removeListener(_onRevision);
    _searchController.dispose();
    super.dispose();
  }

  // 홈 + 탐색·마이·알림이 쓰는 전역 데이터를 여기서 채운다
  Future<void> _fetchHomeData() async {
    await ApiService.loadNotiPrefs();
    try {
      final results = await Future.wait([
        ApiService.fetchPosts(),
        ApiService.fetchServices(),
        ApiService.fetchMyWishServiceIds(),
        ApiService.fetchMyWishPostIds(),
        ApiService.fetchNotifications().catchError((_) => <NotifItem>[]),
      ]);
      if (!mounted) return;
      setState(() {
        kPosts
          ..clear()
          ..addAll(results[0] as List<PostData>);
        kServices
          ..clear()
          ..addAll(results[1] as List<ServiceItem>);
        wishedServiceIds.value = results[2] as Set<String>;
        wishedPostIds.value = results[3] as Set<String>;
        kNotifs
          ..clear()
          ..addAll(results[4] as List<NotifItem>);
      });
      postsRevision.value++;
    } catch (_) {
      // 홈 화면은 데이터 없이도 동작한다
    }
  }

  void _openCategory(String cat) {
    Navigator.of(context).push(SlideRoute(
      page: CategoryPage(category: cat, onRequest: () => widget.onRequestQuote(cat)),
    ));
  }

  /// 검색창 → AI 픽으로 넘겨서 이어서 매칭
  void _submitSearch() {
    final q = _searchController.text.trim();
    _searchController.clear();
    FocusScope.of(context).unfocus();
    aiPickDraft.value = q.isEmpty ? '$_selectedCategory ' : '$_selectedCategory $q';
    widget.onNavigateToAiPick();
  }

  List<PostData> get _openPosts => kPosts.where((p) => p.status != 'CLOSED').toList();

  @override
  Widget build(BuildContext context) {
    if (_showNotifications) {
      return NotificationPage(
        onBack: () => setState(() => _showNotifications = false),
        onUnreadChanged: (_) => setState(() {}),
      );
    }
    if (_selectedPost != null) {
      return PostDetailPage(
        post: _selectedPost!,
        onBack: () => setState(() => _selectedPost = null),
        onNavigateToQuote: () {
          final cat = _selectedPost!.cat;
          setState(() => _selectedPost = null);
          widget.onRequestQuote(cat);
        },
        onNavigateToChat: (hostName) {
          setState(() => _selectedPost = null);
          widget.onNavigateToChat?.call(hostName);
        },
      );
    }

    final posts = _openPosts;
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _fetchHomeData,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        children: [
          _buildTopBar(),
          Container(height: 1, color: AppColors.border),
          _buildHero(posts),
          _buildSectionHeader('카테고리', hasMore: false),
          _buildCategoryRow(),
          _buildSectionHeader('추천 $_selectedCategory', onMoreTap: () => _openCategory(_selectedCategory)),
          _buildRecommendations(),
          const SizedBox(height: 10),
          _buildQuoteBanner(),
          _buildSectionHeader('최근 모집 중인 게시글', onMoreTap: widget.onNavigateToSearch),
          if (posts.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              child: Text('아직 올라온 요청이 없어요. 첫 요청을 올려보세요!',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.mid)),
            )
          else
            ...posts.take(5).map((p) => PostItem(post: p, onTap: () => setState(() => _selectedPost = p))),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ── 상단바 ─────────────────────────────────────
  Widget _buildTopBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      color: AppColors.surface,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text.rich(
            TextSpan(
              text: '청주',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.primary, letterSpacing: -1),
              children: [TextSpan(text: ' HUB', style: TextStyle(color: AppColors.dark))],
            ),
          ),
          Row(
            children: [
              GestureDetector(
                onTap: () => setState(() => _showNotifications = true),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _buildTopbarIcon(Icons.notifications_none),
                    if (_notifUnread > 0)
                      Positioned(
                        right: -3,
                        top: -3,
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: const BoxDecoration(color: AppColors.orange, shape: BoxShape.circle),
                          child: Center(
                            child: Text(_notifUnread > 9 ? '9+' : '$_notifUnread',
                                style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: widget.onNavigateToMyPage,
                child: _buildTopbarIcon(Icons.person_outline, isGray: true),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTopbarIcon(IconData icon, {bool isGray = false}) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: isGray ? AppColors.grayBg : AppColors.primary3,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: isGray ? AppColors.mid : AppColors.primary, size: 18),
    );
  }

  // ── 히어로 ─────────────────────────────────────
  Widget _buildHero(List<PostData> posts) {
    final serviceCount = kListings.length + kServices.length;
    final totalBids = posts.fold<int>(0, (s, p) => s + bidCountOf(p));
    final avgBids = posts.isEmpty ? 0.0 : totalBids / posts.length;

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.purple2, AppColors.primary2],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(top: -60, right: -50, child: _circle(220, Colors.white.withAlpha(26))),
          Positioned(bottom: -40, left: -30, child: _circle(150, AppColors.teal.withAlpha(46))),
          Positioned(top: 40, right: 120, child: _circle(40, Colors.white.withAlpha(38))),
          Positioned(bottom: 80, right: 30, child: _circle(70, Colors.white.withAlpha(20))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: Colors.white.withAlpha(38), borderRadius: BorderRadius.circular(30)),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.swap_horizontal_circle_outlined, color: Colors.white, size: 14),
                      SizedBox(width: 6),
                      Text('역매칭 예약 플랫폼', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11)),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  '모임, 조건 먼저 올리면\n사장님이 찾아옵니다',
                  style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900, height: 1.15, letterSpacing: -1),
                ),
                const SizedBox(height: 10),
                Text(
                  '펜션 · 식당 · 전세버스 · 워크숍 · 파티룸까지\n모임에 필요한 모든 서비스를 한 곳에서',
                  style: TextStyle(color: Colors.white.withAlpha(217), fontSize: 13, height: 1.6),
                ),
                const SizedBox(height: 20),
                // 카테고리 선택 칩
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: kCategories.map((c) {
                      final isSel = _selectedCategory == c.name;
                      return GestureDetector(
                        onTap: () => setState(() => _selectedCategory = c.name),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: isSel ? Colors.white : Colors.white.withAlpha(51),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(c.name,
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: isSel ? AppColors.primary : Colors.white)),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 10),
                // 검색 인풋 + 버튼 → AI 픽
                Container(
                  height: 48,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                  child: Row(
                    children: [
                      const SizedBox(width: 14),
                      const Icon(Icons.search_rounded, color: AppColors.light, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          textInputAction: TextInputAction.search,
                          style: const TextStyle(fontSize: 13, color: AppColors.dark, fontWeight: FontWeight.w600),
                          decoration: InputDecoration(
                            hintText: '$_selectedCategory · 지역, 인원, 날짜를 입력하세요',
                            hintStyle: const TextStyle(color: AppColors.light, fontSize: 13, fontWeight: FontWeight.w400),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                          onSubmitted: (_) => _submitSearch(),
                        ),
                      ),
                      GestureDetector(
                        onTap: _submitSearch,
                        child: Container(
                          margin: const EdgeInsets.all(5),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(10)),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.auto_awesome, size: 12, color: Colors.white),
                              SizedBox(width: 4),
                              Text('AI 찾기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _glassChip('서비스 $serviceCount곳'),
                    _glassChip('모집 중 요청 ${posts.length}건'),
                    _glassChip('요청당 제안 ${avgBids.toStringAsFixed(1)}개'),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _circle(double size, Color color) =>
      Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));

  Widget _glassChip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: Colors.white.withAlpha(38), borderRadius: BorderRadius.circular(30)),
      child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }

  // ── 섹션 헤더 ───────────────────────────────────
  Widget _buildSectionHeader(String title, {bool hasMore = true, VoidCallback? onMoreTap}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.dark)),
          if (hasMore)
            GestureDetector(
              onTap: onMoreTap,
              child: const Text('전체 보기 →', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
            ),
        ],
      ),
    );
  }

  // ── 카테고리 ───────────────────────────────────
  Widget _buildCategoryRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: kCategories.map((c) {
          final isSelected = _selectedCategory == c.name;
          return Expanded(
            child: GestureDetector(
              onTap: () {
                setState(() => _selectedCategory = c.name);
                _openCategory(c.name);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                height: 65,
                margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary3 : AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: isSelected ? AppColors.primary : AppColors.border, width: 1.5),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(c.emoji, style: const TextStyle(fontSize: 18)),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(c.name,
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: isSelected ? AppColors.primary : AppColors.mid)),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ── 추천 ○○ ────────────────────────────────────
  Widget _buildRecommendations() {
    final items = listingsFor(_selectedCategory, '인기순').take(5).toList();
    final meta = catMeta(_selectedCategory);
    const tags = ['인기', '추천', 'BEST', '프리미엄', '추천'];
    const colors = [AppColors.primary, AppColors.green, AppColors.orange, AppColors.blue, AppColors.pink];
    return SizedBox(
      height: 175,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: ListView.builder(
          key: ValueKey(_selectedCategory),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          physics: const BouncingScrollPhysics(),
          itemCount: items.length,
          itemBuilder: (_, i) => _StayCard(
            title: items[i].name,
            loc: items[i].area,
            price: '${wonShort(items[i].price)}~',
            score: items[i].rating.toStringAsFixed(1),
            tag: items[i].daysAgo <= 7 ? '신규' : tags[i % tags.length],
            color: colors[i % colors.length],
            icon: meta.icon,
            onTap: () => _openCategory(_selectedCategory),
          ),
        ),
      ),
    );
  }

  // ── 역매칭 배너 ─────────────────────────────────
  Widget _buildQuoteBanner() {
    final name = UserSession.instance.name;
    return GestureDetector(
      onTap: () => widget.onRequestQuote(null),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 18),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: AppColors.dark, borderRadius: BorderRadius.circular(20)),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(top: -20, right: -20, child: _circle(100, AppColors.primary.withAlpha(46))),
            Positioned(bottom: -15, left: -15, child: _circle(50, Colors.white.withAlpha(13))),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(color: AppColors.primary.withAlpha(76), borderRadius: BorderRadius.circular(20)),
                        child: const Text('역매칭으로 제안 받기',
                            style: TextStyle(color: AppColors.primaryLight, fontSize: 10, fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        '조건을 올리면 사장님들이\n직접 가격을 제안해요',
                        style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900, height: 1.3),
                      ),
                      const SizedBox(height: 4),
                      Text(name.isEmpty ? '비교하고 고르기만 하면 끝' : '$name님, 비교하고 고르기만 하면 끝',
                          style: const TextStyle(color: Colors.white70, fontSize: 11)),
                    ],
                  ),
                ),
                ElevatedButton(
                  onPressed: () => widget.onRequestQuote(null),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    elevation: 0,
                  ),
                  child: const Text('조건 올리기 →', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════
// 카드
// ════════════════════════════════════════════════
class _StayCard extends StatelessWidget {
  final String title, loc, price, score, tag;
  final Color color;
  final IconData icon;
  final VoidCallback? onTap;
  const _StayCard({
    required this.title,
    required this.loc,
    required this.price,
    required this.score,
    required this.tag,
    required this.color,
    required this.icon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 152,
        margin: const EdgeInsets.only(left: 8, right: 4),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: color.withAlpha(26),
                  borderRadius: const BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16)),
                ),
                child: Stack(
                  children: [
                    Center(child: Icon(icon, size: 32, color: color.withAlpha(128))),
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
                        child: Text(tag, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      const Icon(Icons.location_on, size: 11, color: AppColors.mid),
                      const SizedBox(width: 2),
                      Expanded(
                        child: Text(loc,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: AppColors.mid)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(price, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.primary)),
                      Row(
                        children: [
                          const Icon(Icons.star, size: 12, color: AppColors.yellow),
                          Text(score, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.mid)),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PostItem extends StatelessWidget {
  final PostData post;
  final VoidCallback? onTap;
  const PostItem({super.key, required this.post, this.onTap});

  @override
  Widget build(BuildContext context) {
    final metas = ['${post.catEmoji} ${post.cat}', '📍 ${post.loc}', '👥 ${post.count}', '💰 ${post.budget}'];
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border, width: 1.5),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(post.title,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: metas
                        .map((m) => Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(8)),
                              child: Text(m, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.mid)),
                            ))
                        .toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ValueListenableBuilder<Set<String>>(
                  valueListenable: wishedPostIds,
                  builder: (_, wished, _) => Icon(
                    wished.contains(post.id) ? Icons.bookmark : Icons.bookmark_border_rounded,
                    size: 14,
                    color: wished.contains(post.id) ? AppColors.primary : AppColors.light,
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(color: AppColors.green3, borderRadius: BorderRadius.circular(20)),
                  child: const Text('모집중', style: TextStyle(color: AppColors.successGreen, fontSize: 9, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(height: 4),
                Text('제안 ${bidCountOf(post)}개',
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.primary)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
