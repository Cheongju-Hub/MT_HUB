import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/reverse_data.dart';
import 'post_detail_page.dart';

// ════════════════════════════════════════════════
// 탐색 — 요청 보드 (로그인·홈과 같은 디자인 언어)
//  · 내 요청: 내가 올린 조건에 사장님 제안이 쌓이는 모습
//  · 다른 요청: 지금 올라온 요청들 (시장 분위기 파악)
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

  bool get _mine => _mineSel ?? kPosts.any(isMyPost);

  bool _matchesQuery(PostData p) {
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [p.title, p.loc, p.cat, p.detail, ...p.tags].any((s) => s.toLowerCase().contains(q));
  }

  List<PostData> get _visible {
    final list = kPosts
        .where((p) => (_mine ? isMyPost(p) : !isMyPost(p)) && (_cat == '전체' || p.cat == _cat) && _matchesQuery(p))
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

    final mine = kPosts.where(isMyPost).toList();
    final othersCount = kPosts.length - mine.length;
    final items = _visible;

    return Container(
      color: AppColors.surface,
      child: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          _buildHeader(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: _Segment(
              mine: _mine,
              mineCount: mine.length,
              othersCount: othersCount,
              onChanged: (v) => setState(() => _mineSel = v),
            ),
          ),
          if (_mine && mine.isNotEmpty)
            Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 0), child: _Summary(mine: mine)),
          Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 0), child: _buildSearchBox()),
          const SizedBox(height: 12),
          _buildCategoryChips(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 12, 8),
            child: Row(
              children: [
                Text('${items.length}건', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
                const Spacer(),
                PopupMenuButton<String>(
                  initialValue: _sort,
                  onSelected: (s) => setState(() => _sort = s),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  itemBuilder: (_) => _sorts
                      .map((s) => PopupMenuItem<String>(
                            value: s,
                            child: Text(s, style: TextStyle(fontSize: 14, fontWeight: s == _sort ? FontWeight.w900 : FontWeight.w600)),
                          ))
                      .toList(),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        Text(_sort, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.mid)),
                        const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppColors.mid),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (items.isEmpty)
            _Empty(mine: _mine, searching: _searchCtrl.text.trim().isNotEmpty, onNew: widget.onNavigateToQuote)
          else
            ...items.map((p) => Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: _RequestCard(post: p, mine: isMyPost(p), onTap: () => setState(() => _selectedPost = p)),
                )),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('요청 보드', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -1.2)),
                SizedBox(height: 4),
                Text('올린 조건과 도착한 제안을 한눈에', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: AppColors.mid)),
              ],
            ),
          ),
          GestureDetector(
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
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBox() {
    return Container(
      height: 50,
      padding: const EdgeInsets.only(left: 14),
      decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          const Icon(Icons.search_rounded, color: AppColors.light, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.dark),
              decoration: const InputDecoration(
                hintText: '제목, 지역, 태그로 찾기',
                hintStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: AppColors.light),
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          ),
          if (_searchCtrl.text.isNotEmpty)
            IconButton(
              splashRadius: 18,
              onPressed: () => setState(() => _searchCtrl.clear()),
              icon: const Icon(Icons.cancel_rounded, size: 18, color: AppColors.light),
            ),
        ],
      ),
    );
  }

  Widget _buildCategoryChips() {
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
          final on = _cat == name;
          return GestureDetector(
            onTap: () => setState(() => _cat = name),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? AppColors.dark : AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: on ? AppColors.dark : AppColors.border),
              ),
              child: Text(name,
                  style: TextStyle(fontSize: 13, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: on ? Colors.white : AppColors.mid)),
            ),
          );
        },
      ),
    );
  }
}

// ════════════════════════════════════════════════
// 부품
// ════════════════════════════════════════════════

/// 내 요청 / 다른 요청 — 흰 손잡이가 미끄러지는 토글
class _Segment extends StatelessWidget {
  final bool mine;
  final int mineCount;
  final int othersCount;
  final ValueChanged<bool> onChanged;
  const _Segment({required this.mine, required this.mineCount, required this.othersCount, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget label(String text, int count, bool on, bool value) => Expanded(
          child: GestureDetector(
            onTap: () => onChanged(value),
            behavior: HitTestBehavior.opaque,
            child: Center(
              child: Text.rich(
                TextSpan(
                  text: text,
                  children: [
                    TextSpan(text: '  $count', style: TextStyle(color: on ? AppColors.primary : AppColors.light)),
                  ],
                ),
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: on ? AppColors.dark : AppColors.mid),
              ),
            ),
          ),
        );
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(16)),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [BoxShadow(color: AppColors.dark.withAlpha(20), blurRadius: 8, offset: const Offset(0, 2))],
                ),
              ),
            ),
          ),
          Row(children: [label('내 요청', mineCount, mine, true), label('다른 요청', othersCount, !mine, false)]),
        ],
      ),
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
    final closed = post.status == 'CLOSED' || (left != null && left < 0);
    final urgent = !closed && left != null && left <= 3;
    final dday = closed ? '마감' : (left == null ? null : (left == 0 ? 'D-DAY' : 'D-$left'));
    final highlight = mine && bids > 0 && !closed;

    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: closed ? 0.55 : 1,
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
                            if (mine) ...[
                              const SizedBox(width: 6),
                              const Text('· 내 요청', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
                            ],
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
              _Offers(bids: bids, low: low, budget: budget),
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
          Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.mid)),
        ],
      );
}

/// 제안 현황 — 제안이 있으면 최저가와 예산 게이지, 없으면 기다리는 중
class _Offers extends StatelessWidget {
  final int bids;
  final int low;
  final int budget;
  const _Offers({required this.bids, required this.low, required this.budget});

  @override
  Widget build(BuildContext context) {
    if (bids == 0) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14)),
        child: const Row(
          children: [
            SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.8, color: AppColors.light)),
            SizedBox(width: 8),
            Text('사장님들이 제안을 준비하고 있어요', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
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
              Text('제안 $bids개', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.primary)),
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
            Row(
              children: [
                Text(saved > 0 ? '예산보다 $saved% 저렴해요' : '예산 수준이에요',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: saved > 0 ? AppColors.successGreen : AppColors.mid)),
                const Spacer(),
                Text('예산 ${wonShort(budget)}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.mid)),
              ],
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
