import 'package:flutter/material.dart';
import 'dart:async';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';
import 'notification_page.dart';
import 'post_detail_page.dart';
import 'search_page.dart';

class MainPage extends StatefulWidget {
  final VoidCallback onNavigateToQuote;
  final VoidCallback onNavigateToSearch;
  final VoidCallback onNavigateToAiPick;
  final void Function(String hostName)? onNavigateToChat; // ✅ 채팅 탭 이동
  final void Function(String category, {String query, String? mode}) onNavigateToSearchWithCategory;
  const MainPage({
    super.key,
    required this.onNavigateToQuote,
    required this.onNavigateToSearch,
    required this.onNavigateToAiPick,
    this.onNavigateToChat,
    required this.onNavigateToSearchWithCategory,
  });

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  String selectedCategory = '숙소';
  bool _showNotifications = false;
  // ignore: prefer_final_fields
  bool _isLoading = false;
  String? _errorMsg;
  final _searchController = TextEditingController();
  int get _notifUnread => kNotifs.where((n) => !n.isRead).length; // ✅ 동적 — kNotifs 변경 시 자동 반영
  PostData? _selectedPost; // ✅ 게시글 상세 진입용

  @override
  void initState() {
    super.initState();
    _fetchHomeData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchHomeData() async {
    if (!mounted) return;
    setState(() => _errorMsg = null);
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
    } catch (e) {
      if (mounted) setState(() => _errorMsg = '홈 데이터를 불러오지 못했어요');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_showNotifications) {
      return NotificationPage(
        onBack: () => setState(() => _showNotifications = false),
        onUnreadChanged: (_) => setState(() {}), // ✅ _notifUnread getter가 자동 계산
      );
    }
    // ✅ 게시글 상세 분기
    if (_selectedPost != null) {
      return PostDetailPage(
        post: _selectedPost!,
        onBack: () => setState(() => _selectedPost = null),
        onNavigateToQuote: () {
          setState(() => _selectedPost = null);
          widget.onNavigateToQuote();
        },
        onNavigateToChat: (hostName) {
          setState(() => _selectedPost = null);
          widget.onNavigateToChat?.call(hostName); // ✅ 채팅탭 이동
        },
      );
    }
    if (_errorMsg != null) {
      return ErrorView(
        message: _errorMsg!,
        onRetry: () => setState(() { _errorMsg = null; _fetchHomeData(); }),
      );
    }
    if (_isLoading) {
      return ListView(
        padding: const EdgeInsets.only(top: 18),
        physics: const NeverScrollableScrollPhysics(),
        children: [
          // 추천 숙소 스켈레톤
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            child: SkeletonBox(width: 120, height: 16),
          ),
          SizedBox(
            height: 175,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: 4,
              itemBuilder: (_, _) => const HomeStayCardSkeleton(),
            ),
          ),
          const SizedBox(height: 16),
          // 게시글 스켈레톤
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            child: SkeletonBox(width: 140, height: 16),
          ),
          ...List.generate(3, (_) => const HomePostCardSkeleton()),
        ],
      );
    }
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () async {
        await _fetchHomeData();
        if (mounted) setState(() {});
      },
      child: ListView(
      physics: const BouncingScrollPhysics(),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          color: AppColors.surface,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              RichText(
                text: const TextSpan(
                  text: 'MT',
                  style: TextStyle(fontFamily: 'Nunito', fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.primary, letterSpacing: -1),
                  children: [
                    TextSpan(text: 'Hub', style: TextStyle(color: AppColors.dark)),
                  ],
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
                        if (_notifUnread > 0) // ✅ 동적 뱃지
                          Positioned(
                            right: -3, top: -3,
                            child: Container(
                              width: 16, height: 16,
                              decoration: const BoxDecoration(color: AppColors.orange, shape: BoxShape.circle),
                              child: Center(
                                child: Text('$_notifUnread', style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900)),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              )
            ],
          ),
        ),
        Container(height: 1, color: AppColors.border),
        Container(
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
              Positioned(
                top: -60,
                right: -50,
                child: Container(
                  width: 220,
                  height: 220,
                  decoration: BoxDecoration(color: Colors.white.withAlpha(26), shape: BoxShape.circle),
                ),
              ),
              Positioned(
                bottom: -40,
                left: -30,
                child: Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(color: AppColors.teal.withAlpha(46), shape: BoxShape.circle),
                ),
              ),
              Positioned(
                top: 40,
                right: 120,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: Colors.white.withAlpha(38), shape: BoxShape.circle),
                ),
              ),
              Positioned(
                bottom: 80,
                right: 30,
                child: Container(
                  width: 70,
                  height: 70,
                  decoration: BoxDecoration(color: Colors.white.withAlpha(20), shape: BoxShape.circle),
                ),
              ),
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
                      'MT, 조건 먼저 올리면\n호스트가 찾아옵니다',
                      style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900, height: 1.15, letterSpacing: -1),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '숙소 · 버스 · 장비까지\nMT에 필요한 모든 서비스를 한 곳에서',
                      style: TextStyle(color: Colors.white.withAlpha(217), fontSize: 13, height: 1.6),
                    ),
                    const SizedBox(height: 20),
                    // ✅ 개선된 검색바 — 카테고리 칩 + 검색 인풋 분리
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 카테고리 선택 칩 행
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: ['숙소', '버스', '장비', '케이터링', '액티비티', '포토'].map((cat) {
                              final isSel = selectedCategory == cat;
                              return GestureDetector(
                                onTap: () => setState(() => selectedCategory = cat),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  margin: const EdgeInsets.only(right: 8),
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: isSel ? Colors.white : Colors.white.withAlpha(51),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(cat, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: isSel ? AppColors.primary : Colors.white)),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        // 검색 인풋 + 버튼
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
                                  style: const TextStyle(fontSize: 13, color: AppColors.dark, fontWeight: FontWeight.w600),
                                  decoration: InputDecoration(
                                    hintText: '$selectedCategory · 지역을 입력하세요',
                                    hintStyle: const TextStyle(color: AppColors.light, fontSize: 13),
                                    border: InputBorder.none,
                                    isDense: true,
                                  ),
                                  onSubmitted: (_) {
                                    final q = _searchController.text.trim();
                                    _searchController.clear();
                                    widget.onNavigateToSearchWithCategory(selectedCategory, query: q);
                                  },
                                ),
                              ),
                              GestureDetector(
                                onTap: () {
                                  final q = _searchController.text.trim();
                                  _searchController.clear();
                                  widget.onNavigateToSearchWithCategory(selectedCategory, query: q);
                                },
                                child: Container(
                                  margin: const EdgeInsets.all(5),
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(10)),
                                  child: const Text('검색', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [_glassChip('서비스 1,200+'), _glassChip('응답 평균 2시간'), _glassChip('예약 8,400+')],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _buildSectionHeader('카테고리', hasMore: false),
        SizedBox(
          height: 65,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            physics: const BouncingScrollPhysics(),
            children: [
              _buildCategoryChip('🏠', '숙소'),
              _buildCategoryChip('🚌', '버스'),
              _buildCategoryChip('🎤', '장비'),
              _buildCategoryChip('🍖', '케이터링'),
              _buildCategoryChip('🎮', '액티비티'),
              _buildCategoryChip('📸', '포토'),
            ],
          ),
        ),
        _buildSectionHeader('추천 숙소', onMoreTap: () => widget.onNavigateToSearchWithCategory('전체', mode: 'services')),
        SizedBox(
          height: 175,
          child: Builder(builder: (ctx) {
            // ✅ kServices 숙소 데이터 기반 (실제 ApiService.fetchServices() 결과)
            final stays = kServices.where((s) => s.category == '숙소').take(4).toList();
            final tags  = ['인기', '신규', '추천', '프리미엄'];
            final colors = [AppColors.primary, AppColors.green, AppColors.orange, AppColors.blue];
            return ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              physics: const BouncingScrollPhysics(),
              itemCount: stays.length,
              itemBuilder: (_, i) => _StayCard(
                title: stays[i].title,
                loc: stays[i].location,
                price: stays[i].price,
                score: stays[i].score,
                tag: tags[i % tags.length],
                color: colors[i % colors.length],
                imageUrl: stays[i].imageUrl,
                onTap: () => widget.onNavigateToSearchWithCategory('숙소', query: stays[i].title.split(' ').first),
              ),
            );
          }),
        ),
        const SizedBox(height: 10),
        // 견적 배너
        GestureDetector(
          onTap: widget.onNavigateToQuote, // ✅ _pushQuotePage — onSuccess 마이페이지 동기화
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 18),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: AppColors.dark, borderRadius: BorderRadius.circular(20)),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: -20,
                  right: -20,
                  child: Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(color: AppColors.primary.withAlpha(46), shape: BoxShape.circle),
                  ),
                ),
                Positioned(
                  bottom: -15,
                  left: -15,
                  child: Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(color: Colors.white.withAlpha(13), shape: BoxShape.circle),
                  ),
                ),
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
                            child: const Text('역매칭으로 견적 받기', style: TextStyle(color: AppColors.primaryLight, fontSize: 10, fontWeight: FontWeight.w800)),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            '조건을 올리면 호스트들이\n직접 견적을 보내드려요',
                            style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900, height: 1.3),
                          ),
                          const SizedBox(height: 4),
                          Text('${UserSession.instance.name}님, 평균 2시간 이내 첫 견적 도착', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      onPressed: widget.onNavigateToQuote, // ✅ _pushQuotePage
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        elevation: 0,
                      ),
                      child: const Text('견적 요청하기 →', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        _buildSectionHeader('최근 모집 중인 게시글', onMoreTap: () => widget.onNavigateToSearchWithCategory('전체', mode: 'posts')),
        // ✅ kPosts 실제 데이터 기반 (실제 ApiService.fetchPosts() 결과)
        ...List.generate(kPosts.length > 5 ? 5 : kPosts.length, (i) => PostItem(
          postId: kPosts[i].id,
          title: kPosts[i].title,
          cat: '${kPosts[i].catEmoji} ${kPosts[i].cat}',
          loc: '📍 ${kPosts[i].loc}',
          count: '👥 ${kPosts[i].count}',
          budget: '💰 ${kPosts[i].budget}',
          bidCount: kPosts[i].bidCount,
          onTap: () => setState(() => _selectedPost = kPosts[i]),
        )),
        const SizedBox(height: 24),
      ],
    ), // ListView
    ); // RefreshIndicator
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

  Widget _buildCategoryChip(String emoji, String title) {
    final isSelected = selectedCategory == title;
    return GestureDetector(
      onTap: () {
        setState(() => selectedCategory = title);
        widget.onNavigateToSearchWithCategory(title);
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary3 : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: isSelected ? AppColors.primary : AppColors.border, width: 1.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 3),
            Text(title, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: isSelected ? AppColors.primary : AppColors.mid)),
          ],
        ),
      ),
    );
  }

  Widget _glassChip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: Colors.white.withAlpha(38), borderRadius: BorderRadius.circular(30)),
      child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}

class _StayCard extends StatelessWidget {
  final String title, loc, price, score, tag;
  final Color color;
  final String? imageUrl;
  final VoidCallback? onTap; // ✅ 외부 탭 콜백
  const _StayCard({required this.title, required this.loc, required this.price, required this.score, required this.tag, required this.color, this.imageUrl, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap, // ✅ onTap null이면 탭 무반응 (모든 카드에 onTap 연결됨)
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
                image: imageUrl != null
                  ? DecorationImage(image: NetworkImage(imageUrl!), fit: BoxFit.cover)
                  : null,
              ),
              child: Stack(
                children: [
                  if (imageUrl == null) Center(child: Icon(Icons.home_work, size: 32, color: color.withAlpha(128))),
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
                Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 3),
                Row(
                  children: [
                    const Icon(Icons.location_on, size: 11, color: AppColors.mid),
                    const SizedBox(width: 2),
                    Text(loc, style: const TextStyle(fontSize: 10, color: AppColors.mid)),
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
    ), // GestureDetector
    );
  }
}

class PostItem extends StatelessWidget {
  final String title, cat, loc, count, budget;
  final String postId; // ✅ 찜 상태 기준 키
  final int bidCount;
  final VoidCallback? onTap;
  const PostItem({super.key, required this.title, required this.postId, required this.cat, required this.loc, required this.count, required this.budget, required this.bidCount, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap, // ✅ onTap null이면 탭 무반응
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
                Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [cat, loc, count, budget].map((meta) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(8)),
                    child: Text(meta, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.mid)),
                  )).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // ✅ 게시글 찜 상태 — ValueNotifier로 전파
              ValueListenableBuilder<Set<String>>(
                valueListenable: wishedPostIds,
                builder: (_, wished, _) => Icon(
                  wished.contains(postId) ? Icons.bookmark : Icons.bookmark_border_rounded,
                  size: 14,
                  color: wished.contains(postId) ? AppColors.primary : AppColors.light,
                ),
              ),
              const SizedBox(height: 2),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: AppColors.green3, borderRadius: BorderRadius.circular(20)),
                child: const Text('모집중', style: TextStyle(color: AppColors.successGreen, fontSize: 9, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 4),
              Text('견적 $bidCount개', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.primary)),
            ],
          ),
        ],
      ),
    ), // GestureDetector
    );
  }
}

// ── 게시글 더미 데이터 모델 ─────────────────────
