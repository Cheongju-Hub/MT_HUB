import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/reverse_data.dart';
import '../models/user_session.dart';
import 'post_detail_page.dart';

// ════════════════════════════════════════════════
// 탐색 — 요청 보드 (홈과 같은 톤: 흰 상단바 → 그라디언트 요약 → 필터 → 카드)
//  · 내 요청: 내가 올린 조건에 사장님 제안이 쌓이는 모습
//  · 다른 요청: 지금 청주에서 올라온 요청들 (시장 분위기 파악)
// ════════════════════════════════════════════════
class SearchPage extends StatefulWidget {
  final VoidCallback onNavigateToQuote;
  final void Function(String hostName)? onNavigateToChat;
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
  bool? _mineSel; // null = 자동 (내 요청이 있으면 내 요청부터)
  late String _cat = widget.initialCategory;
  late final _searchCtrl = TextEditingController(text: widget.initialQuery);
  String _sort = '최신순';
  PostData? _selectedPost;

  static const _sorts = ['최신순', '제안 많은순', '마감 임박순'];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    postsRevision.addListener(_onRevision);
  }

  @override
  void dispose() {
    postsRevision.removeListener(_onRevision);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onRevision() {
    if (mounted) setState(() {});
  }

  /// 외부(네비게이션)에서 카테고리를 지정해 열 때 사용
  void updateCategory(String category, {String query = '', String? mode}) {
    setState(() {
      _cat = category;
      _searchCtrl.text = query;
      _mineSel = false;
    });
  }

  /// 요청을 올린 직후 "내 요청" 탭으로 전환
  void showMine() {
    setState(() {
      _mineSel = true;
      _cat = '전체';
      _searchCtrl.clear();
      _selectedPost = null;
    });
  }

  bool _isMine(PostData p) {
    final me = UserSession.instance;
    if (p.userId != null && p.userId == me.userId) return true;
    return me.name.isNotEmpty && p.authorName == me.name;
  }

  bool get _mine => _mineSel ?? kPosts.any(_isMine);

  bool _matchesQuery(PostData p) {
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [p.title, p.loc, p.cat, p.detail, ...p.tags].any((s) => s.toLowerCase().contains(q));
  }

  List<PostData> get _visible {
    final list = kPosts
        .where((p) => (_mine ? _isMine(p) : !_isMine(p)) && (_cat == '전체' || p.cat == _cat) && _matchesQuery(p))
        .toList();
    if (_sort == '제안 많은순') {
      list.sort((a, b) => bidCountOf(b).compareTo(bidCountOf(a)));
    } else if (_sort == '마감 임박순') {
      list.sort((a, b) => (daysLeftOf(a) ?? 9999).compareTo(daysLeftOf(b) ?? 9999));
    }
    return list;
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
        onNavigateToChat: (hostName) {
          setState(() => _selectedPost = null);
          widget.onNavigateToChat?.call(hostName);
        },
      );
    }

    final mine = kPosts.where(_isMine).toList();
    final openCount = kPosts.length - mine.length;
    final items = _visible;

    return ListView(
      physics: const BouncingScrollPhysics(),
      children: [
        _buildTopBar(),
        Container(height: 1, color: AppColors.border),
        _Hero(mine: mine, openCount: openCount, onNewRequest: widget.onNavigateToQuote),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
          child: Row(
            children: [
              _SegTab(label: '내 요청', count: mine.length, on: _mine, onTap: () => setState(() => _mineSel = true)),
              const SizedBox(width: 8),
              _SegTab(label: '다른 요청', count: openCount, on: !_mine, onTap: () => setState(() => _mineSel = false)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
          child: _buildSearchBox(),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            physics: const BouncingScrollPhysics(),
            children: [
              _FilterChip(label: '전체', on: _cat == '전체', onTap: () => setState(() => _cat = '전체')),
              ...kCategories.map((c) => _FilterChip(
                    label: '${c.emoji} ${c.name}',
                    on: _cat == c.name,
                    onTap: () => setState(() => _cat = c.name),
                  )),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
          child: Row(
            children: [
              Text(_mine ? '내 요청' : '다른 요청', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.dark)),
              const SizedBox(width: 6),
              Text('${items.length}건', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.primary)),
              const Spacer(),
              PopupMenuButton<String>(
                initialValue: _sort,
                onSelected: (s) => setState(() => _sort = s),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                itemBuilder: (_) => _sorts
                    .map((s) => PopupMenuItem<String>(
                          value: s,
                          child: Text(s, style: TextStyle(fontSize: 13, fontWeight: s == _sort ? FontWeight.w900 : FontWeight.w600)),
                        ))
                    .toList(),
                child: Row(
                  children: [
                    const Icon(Icons.swap_vert_rounded, size: 16, color: AppColors.mid),
                    const SizedBox(width: 2),
                    Text(_sort, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (items.isEmpty)
          _EmptyState(
            mine: _mine,
            searching: _searchCtrl.text.trim().isNotEmpty,
            onTap: widget.onNavigateToQuote,
          )
        else
          ...items.map((p) => _RequestCard(post: p, mine: _isMine(p), onTap: () => setState(() => _selectedPost = p))),
        const SizedBox(height: 24),
      ],
    );
  }

  // ── 상단바 ─────────────────────────────────────
  Widget _buildTopBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      color: AppColors.surface,
      child: Row(
        children: [
          const Text('요청 보드', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -1)),
          const Spacer(),
          GestureDetector(
            onTap: widget.onNavigateToQuote,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(12)),
              child: const Row(
                children: [
                  Icon(Icons.add_rounded, size: 16, color: AppColors.primary),
                  SizedBox(width: 3),
                  Text('조건 올리기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBox() {
    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Row(
        children: [
          const SizedBox(width: 14),
          const Icon(Icons.search_rounded, color: AppColors.light, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              style: const TextStyle(fontSize: 13, color: AppColors.dark, fontWeight: FontWeight.w600),
              decoration: const InputDecoration(
                hintText: '제목, 지역, 태그로 찾기',
                hintStyle: TextStyle(color: AppColors.light, fontSize: 13, fontWeight: FontWeight.w400),
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          ),
          if (_searchCtrl.text.isNotEmpty)
            GestureDetector(
              onTap: () => setState(() => _searchCtrl.clear()),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Icon(Icons.cancel_rounded, size: 18, color: AppColors.light),
              ),
            ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════
// 상단 요약 — 홈 히어로와 같은 그라디언트
// ════════════════════════════════════════════════
class _Hero extends StatelessWidget {
  final List<PostData> mine;
  final int openCount;
  final VoidCallback onNewRequest;
  const _Hero({required this.mine, required this.openCount, required this.onNewRequest});

  @override
  Widget build(BuildContext context) {
    final total = mine.fold<int>(0, (a, p) => a + bidCountOf(p));
    int bestSaved = 0;
    int lowest = 0;
    for (final p in mine) {
      final b = parseWon(p.budget);
      final l = lowestBidOf(p);
      if (l > 0 && (lowest == 0 || l < lowest)) lowest = l;
      if (b > 0 && l > 0 && l < b) {
        final sv = ((b - l) * 100 / b).round();
        if (sv > bestSaved) bestSaved = sv;
      }
    }
    final empty = mine.isEmpty;
    final title = empty
        ? '조건만 올리면\n사장님이 가격을 불러요'
        : (total == 0 ? '요청 ${mine.length}건,\n제안을 기다리는 중이에요' : '내 요청 ${mine.length}건에\n제안 $total개가 도착했어요');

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
          Positioned(top: -50, right: -40, child: _circle(170, Colors.white.withAlpha(26))),
          Positioned(bottom: -36, left: -26, child: _circle(110, AppColors.teal.withAlpha(46))),
          Positioned(top: 30, right: 110, child: _circle(30, Colors.white.withAlpha(38))),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: Colors.white.withAlpha(38), borderRadius: BorderRadius.circular(30)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.campaign_rounded, color: Colors.white, size: 14),
                      const SizedBox(width: 6),
                      Text(empty ? '지금 모집 중인 요청 $openCount건' : '내 요청 현황',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11)),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(title,
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.white, height: 1.25, letterSpacing: -0.8)),
                const SizedBox(height: 16),
                if (!empty && total > 0)
                  Row(
                    children: [
                      _HeroStat(label: '최저 제안가', value: wonShort(lowest)),
                      const SizedBox(width: 8),
                      _HeroStat(label: '예산 대비', value: bestSaved > 0 ? '-$bestSaved%' : '-'),
                      const SizedBox(width: 8),
                      _HeroStat(label: '받은 제안', value: '$total개'),
                    ],
                  )
                else
                  GestureDetector(
                    onTap: onNewRequest,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                      child: Text(empty ? '조건 올리기 →' : '새 요청 올리기 →',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.primary)),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Widget _circle(double size, Color color) =>
      Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

class _HeroStat extends StatelessWidget {
  final String label;
  final String value;
  const _HeroStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: Colors.white.withAlpha(38), borderRadius: BorderRadius.circular(14)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white.withAlpha(217))),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════
// 필터
// ════════════════════════════════════════════════
class _SegTab extends StatelessWidget {
  final String label;
  final int count;
  final bool on;
  final VoidCallback onTap;
  const _SegTab({required this.label, required this.count, required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? AppColors.primary3 : AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: on ? AppColors.primary : AppColors.border, width: 1.5),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: on ? AppColors.primary : AppColors.mid)),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(
                  color: on ? AppColors.primary : AppColors.bg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text('$count',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: on ? Colors.white : AppColors.light)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback onTap;
  const _FilterChip({required this.label, required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? AppColors.primary : AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? AppColors.primary : AppColors.border, width: 1.5),
          ),
          child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: on ? Colors.white : AppColors.mid)),
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════
// 요청 카드 — 내 예산 대비 가장 낮은 제안을 게이지로 보여준다
// ════════════════════════════════════════════════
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
    final closed = post.status == 'CLOSED' || (left != null && left < 0);
    final dday = closed ? '마감' : (left == null ? '' : (left == 0 ? 'D-DAY' : 'D-$left'));
    final highlight = mine && bids > 0;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.fromLTRB(18, 0, 18, 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: highlight ? AppColors.primary : AppColors.border, width: highlight ? 2 : 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(color: meta.tint, borderRadius: BorderRadius.circular(20)),
                  child: Text('${meta.emoji} ${meta.name}',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: meta.color)),
                ),
                if (mine) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(20)),
                    child: const Text('내 요청', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.primary)),
                  ),
                ],
                const Spacer(),
                if (dday.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: closed ? AppColors.bg : (left != null && left <= 3 ? AppColors.orangeBg : AppColors.green3),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(dday,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: closed ? AppColors.light : (left != null && left <= 3 ? AppColors.orange : AppColors.successGreen),
                        )),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(post.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark, height: 1.35)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                '📍 ${post.loc}',
                '👥 ${post.count}',
                '💰 ${post.budget}',
                if (post.schedule != null) '📅 ${post.schedule!.split(' ').first}',
              ]
                  .map((m) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(8)),
                        child: Text(m, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.mid)),
                      ))
                  .toList(),
            ),
            const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider(height: 1, color: AppColors.border)),
            _OfferGauge(budget: budget, low: low, bids: bids),
          ],
        ),
      ),
    );
  }
}

class _OfferGauge extends StatelessWidget {
  final int budget;
  final int low;
  final int bids;
  const _OfferGauge({required this.budget, required this.low, required this.bids});

  @override
  Widget build(BuildContext context) {
    if (bids == 0) {
      return const Row(
        children: [
          SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.8, color: AppColors.light)),
          SizedBox(width: 8),
          Text('사장님들의 제안을 기다리는 중', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.mid)),
        ],
      );
    }
    final hasBudget = budget > 0 && low > 0;
    final ratio = hasBudget ? (low / budget).clamp(0.0, 1.0).toDouble() : 0.0;
    final saved = hasBudget && low < budget ? ((budget - low) * 100 / budget).round() : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('제안 $bids개', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
            const Spacer(),
            if (low > 0) ...[
              const Text('최저 ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.mid)),
              Text(wonShort(low), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
            ],
          ],
        ),
        if (hasBudget) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Stack(
              children: [
                Container(height: 6, color: AppColors.bg),
                FractionallySizedBox(
                  widthFactor: ratio,
                  child: Container(
                    height: 6,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(colors: [AppColors.primary, AppColors.purple2]),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(saved > 0 ? '예산보다 $saved% 낮아요' : '예산 수준이에요',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: saved > 0 ? AppColors.green : AppColors.mid)),
              const Spacer(),
              Text('예산 ${wonShort(budget)}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.light)),
            ],
          ),
        ],
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  final bool mine;
  final bool searching;
  final VoidCallback onTap;
  const _EmptyState({required this.mine, required this.searching, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final title = searching ? '검색 결과가 없어요' : (mine ? '아직 올린 요청이 없어요' : '조건에 맞는 요청이 없어요');
    final sub = searching ? '다른 단어로 찾아보세요' : (mine ? '조건을 올리면 사장님들이 가격을 제안해요' : '다른 카테고리를 골라보세요');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 18),
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(18)),
            child: Icon(searching ? Icons.search_off_rounded : Icons.inbox_rounded, size: 28, color: AppColors.primary),
          ),
          const SizedBox(height: 14),
          Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
          const SizedBox(height: 4),
          Text(sub, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.mid)),
          if (mine && !searching) ...[
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('조건 올리기 →', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
          ],
        ],
      ),
    );
  }
}
