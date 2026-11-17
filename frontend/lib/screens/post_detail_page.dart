import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/user_session.dart';
import '../models/reverse_data.dart';
import '../services/api_service.dart';
import '../services/app_mode.dart';
import '../widgets/post_edit_sheet.dart';
import '../core/korean_text.dart';
import '../widgets/quote_sheet.dart';
import '../widgets/common.dart';
import '../widgets/confetti.dart';
import '../widgets/nudge_hosts_sheet.dart';
import 'service_detail_page.dart';

class PostDetailPage extends StatefulWidget {
  final PostData post;
  final VoidCallback onBack;
  final VoidCallback onNavigateToQuote;
  final void Function(String hostName, {String? postId})? onNavigateToChat; // ✅ 호스트 채팅 이동

  const PostDetailPage({
    super.key,
    required this.post,
    required this.onBack,
    required this.onNavigateToQuote,
    this.onNavigateToChat,
  });

  @override
  State<PostDetailPage> createState() => _PostDetailPageState();
}

class _PostDetailPageState extends State<PostDetailPage> {
  bool _byRating = false; // 제안 정렬: 최저가순(기본) / 평점순
  // ✅ ValueNotifier 구독 — 외부에서 찜 변경 시 자동 반영
  late VoidCallback _wishListener;

  /// "사장님 제안" 머리 — 내 요청에 제안이 와 있으면 열자마자 여기로 내려간다
  final _bidsKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _wishListener = () { if (mounted) setState(() {}); };
    wishedPostIds.addListener(_wishListener);
    // 제안을 기다리며 이 화면을 보고 있는데 제안이 도착하면(소켓 알림 → 목록 새로고침) 바로 바뀌어야 한다.
    // 전에는 배너만 뜨고 이 화면은 "아직 제안이 없어요"로 남았다 (전시 시연의 핵심 장면)
    postsRevision.addListener(_wishListener);
    nudgedServices.addListener(_wishListener);
    savedHostMode.addListener(_wishListener); // "사장님 모드로"를 누르면 아래 버튼이 바로 바뀐다
    // 홈의 "제안 N개 비교하고 고르기"로 들어왔는데 첫 화면은 그림·내가 쓴 조건뿐이고 제안은 스크롤해야 보였다.
    // 모집 중인 내 요청에 제안이 있으면 제안 목록으로 바로 내려 준다 (조건은 위로 올리면 그대로 있다)
    if (_isOwner && _post.isOpen && _post.bids.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _bidsKey.currentContext;
        if (!mounted || ctx == null) return;
        // 위에 나타나는 뒤로가기 상단바(상태 표시줄 + 52) 아래로 제목이 오게
        final viewport = Scrollable.of(ctx).position.viewportDimension;
        final under = MediaQuery.paddingOf(context).top + 52 + 8;
        Scrollable.ensureVisible(ctx, alignment: (under / viewport).clamp(0.0, 0.5),
            duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
      });
    }
  }

  @override
  void dispose() {
    wishedPostIds.removeListener(_wishListener);
    postsRevision.removeListener(_wishListener);
    nudgedServices.removeListener(_wishListener);
    savedHostMode.removeListener(_wishListener);
    super.dispose();
  }

  bool get _isWished => wishedPostIds.value.contains(widget.post.id);

  // ✅ 이 게시글의 작성자(게스트)가 나 자신인지 — 아니면 호스트로서 견적 제출 가능
  bool get _isOwner => isMyPost(widget.post);

  /// 수정·마감·견적 제출 결과가 바로 보이도록 최신 목록의 글을 우선한다
  PostData get _post => kPosts.where((p) => p.id == widget.post.id).firstOrNull ?? widget.post;

  /// 이 글에 내가 보낸 견적 — 서버는 글 하나에 호스트당 견적 하나만 받는다
  BidItem? _myBid(PostData post) {
    final me = UserSession.instance.userId;
    if (me == null) return null;
    return post.bids.where((b) => b.hostId == me).firstOrNull;
  }

  /// 서비스를 등록한 호스트만 견적을 보낼 수 있다. 확인이 실패하면 서버 판단에 맡긴다
  bool _openingQuote = false; // 확인하는 동안 두 번 누르면 시트가 두 개 열렸다

  Future<void> _openQuoteSheet() async {
    if (_openingQuote) return;
    _openingQuote = true;
    try {
      await _openQuoteSheetOnce();
    } finally {
      _openingQuote = false;
    }
  }

  Future<void> _openQuoteSheetOnce() async {
    try {
      final mine = await ApiService.fetchMyServices();
      if (!mounted) return;
      if (mine.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('견적은 사장님만 보낼 수 있어요. 마이 > 사장님 메뉴에서 서비스를 먼저 등록해주세요'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.orange,
          duration: Duration(seconds: 3),
        ));
        return;
      }
    } catch (_) {
      if (!mounted) return;
    }
    _showSubmitQuoteSheet();
  }

  /// 목록을 다시 받아 수정·마감 결과를 모든 화면에 반영한다
  Future<void> _refreshPosts() async {
    final posts = await ApiService.fetchPosts();
    kPosts..clear()..addAll(posts);
    postsRevision.value++;
  }

  Future<void> _editPost() async {
    final saved = await showPostEditSheet(context, widget.post);
    if (!saved || !mounted) return;
    try {
      await _refreshPosts();
    } catch (_) {}
    if (!mounted) return;
    setState(() {}); // 화면에 남아 고친 내용을 바로 보여준다
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('요청을 수정했어요'),
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.successGreen,
      duration: Duration(seconds: 2),
    ));
  }

  void _confirmClosePost() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('요청 마감', style: TextStyle(fontWeight: FontWeight.w900)),
        // 받은 제안이 있으면 마감 뒤엔 그 제안도 수락할 수 없다는 것까지 알린다
        content: Text('마감하면 더 이상 제안을 받을 수 없어요.${widget.post.bids.isNotEmpty ? ' 받은 제안 ${widget.post.bids.length}개도 수락할 수 없게 돼요.' : ''} 마감할까요?', style: const TextStyle(fontSize: 13, color: AppColors.mid)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('닫기', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700))),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ApiService.closePost(widget.post.id);
                await _refreshPosts();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('요청을 마감했어요'),
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: AppColors.mid,
                  duration: Duration(seconds: 2),
                ));
                widget.onBack();
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(e is ApiException ? e.message : '요청을 마감하지 못했어요. 다시 시도해주세요'),
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: AppColors.orange,
                  duration: const Duration(seconds: 3),
                ));
              }
            },
            child: const Text('마감하기', style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleWish() async {
    if (!await ApiService.toggleWish(widget.post.id, post: true) && mounted) showWishFailed(context);
  }

  @override
  Widget build(BuildContext context) {
    final post = _post;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) { if (!didPop && Visibility.of(context)) widget.onBack(); }, // 다른 탭에 가려져 있으면 닫지 않는다
      child: Scaffold(
      backgroundColor: AppColors.bg,
      body: StatusBarScrim(showAfter: 160, title: post.title, onBack: widget.onBack, child: Stack( // 히어로(200)가 지나가면 상태 표시줄 뒤에 배경 + 뒤로가기 상단바
        children: [
          CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // ── 히어로 헤더 ──────────────────────
              SliverToBoxAdapter(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(0, 0, 0, 0),
                  child: Stack(
                    children: [
                      Container(
                        height: 200,
                        color: AppColors.dark,
                        child: Stack(
                          children: [
                            // 카테고리 분위기 사진 위에 카테고리 색을 덮는다 — 색만 있던 머리가 밋밋해 "잘 만든 앱" 첫인상이 약했다.
                            // 마감된 글은 사진을 흑백으로, 회색을 덮어 끝났다는 걸 보인다
                            if (kCategoryPhotos[post.cat] case final photo?)
                              Positioned.fill(
                                child: post.isOpen
                                    ? AppImage(photo)
                                    : ColorFiltered(colorFilter: const ColorFilter.matrix([0.33, 0.33, 0.33, 0, 0, 0.33, 0.33, 0.33, 0, 0, 0.33, 0.33, 0.33, 0, 0, 0, 0, 0, 1, 0]), child: AppImage(photo)),
                              ),
                            Positioned.fill(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: post.isOpen
                                        ? [Color.lerp(catMeta(post.cat).color, AppColors.dark, 0.4)!.withAlpha(115), catMeta(post.cat).color.withAlpha(200)]
                                        : [AppColors.dark.withAlpha(170), AppColors.mid.withAlpha(220)],
                                  ),
                                ),
                              ),
                            ),
                            SafeArea(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    IconButton(
                                      icon: Container(
                                        width: 36, height: 36,
                                        decoration: BoxDecoration(color: Colors.white.withAlpha(38), borderRadius: BorderRadius.circular(12)),
                                        child: const Icon(Icons.chevron_left, color: Colors.white, size: 22),
                                      ),
                                      tooltip: '뒤로',
                                      onPressed: widget.onBack,
                                    ),
                                    // 찜은 하단 버튼 하나로 (위·아래 두 개가 같은 일을 했다)
                                  ],
                                ),
                              ),
                            ),
                            Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const SizedBox(height: 36),
                                  Icon(catMeta(post.cat).icon, size: 44, color: Colors.white),
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                    decoration: BoxDecoration(color: Colors.white.withAlpha(38), borderRadius: BorderRadius.circular(20)),
                                    child: Text(post.cat, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 내 요청이 아직 모집 중이면 직접 마감할 수 있다
                      if (_isOwner && post.isOpen)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: _editPost,
                              child: const Text('요청 수정', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.mid)),
                            ),
                            TextButton(
                              onPressed: _confirmClosePost,
                              child: const Text('요청 마감하기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.orange)),
                            ),
                          ],
                        ),
                      // ── 상태 + 마감 ───────────────
                      Builder(builder: (ctx) {
                        // D-day 계산
                        final parts = post.deadline.split('.');
                        final deadlineDate = parts.length == 3
                            ? DateTime.tryParse('${parts[0]}-${parts[1]}-${parts[2]}')
                            : null;
                        final now = clock.now();
                        final diff = deadlineDate?.difference(DateTime(now.year, now.month, now.day)).inDays;
                        final isExpired = !post.isOpen || (diff != null && diff < 0); // 직접 마감·수락으로 닫힌 글도 마감
                        final dDay = isExpired ? '' : diff == null ? '' : diff == 0 ? ' · D-DAY' : ' · D-$diff';
                        return Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(
                                color: isExpired ? AppColors.bg : AppColors.green3,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                post.isCompleted || isExpired ? closedLabel(post) : '모집중',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: isExpired ? AppColors.light : AppColors.successGreen),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(Icons.access_time_rounded, size: 13, color: diff != null && diff <= 3 && !isExpired ? AppColors.orange : AppColors.light),
                            const SizedBox(width: 3),
                            Text(
                              post.schedule == null ? '일정 협의' : '이용일 ${post.deadline}$dDay',
                              style: TextStyle(
                                fontSize: 11,
                                color: diff != null && diff <= 3 && !isExpired ? AppColors.orange : AppColors.mid,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        );
                      }),
                      const SizedBox(height: 12),
                      Text(post.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5, height: 1.3)),
                      const SizedBox(height: 12),

                      // ── 작성자 ─────────────────────
                      Row(
                        children: [
                          Container(
                            width: 32, height: 32,
                            decoration: BoxDecoration(gradient: const LinearGradient(colors: [AppColors.primary, AppColors.primary2]), borderRadius: BorderRadius.circular(10)),
                            child: Center(child: Text(post.authorName[0], style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900))),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(post.authorName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
                              Text('작성자 · ${post.authorBadge}', style: const TextStyle(fontSize: 10, color: AppColors.mid, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // ── 조건 요약 카드 ─────────────
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border, width: 1.5)),
                        child: Column(
                          children: [
                            _buildCondRow(Icons.location_on_rounded, '지역', post.loc),
                            const Divider(height: 16, color: AppColors.border),
                            _buildCondRow(Icons.groups_rounded, '인원', post.count),
                            const Divider(height: 16, color: AppColors.border),
                            _buildCondRow(Icons.account_balance_wallet_outlined, '예산', post.budget),
                            if (post.schedule != null && post.schedule!.isNotEmpty) ...[
                              const Divider(height: 16, color: AppColors.border),
                              _buildCondRow(Icons.calendar_today_rounded, '일정', scheduleLabel(post.schedule)),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      // ── 상세 내용 ──────────────────
                      const Text('상세 내용', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
                      const SizedBox(height: 8),
                      Text(post.detail, style: const TextStyle(fontSize: 13, color: AppColors.mid, height: 1.7, fontWeight: FontWeight.w500)),
                      const SizedBox(height: 16),

                      // ── 요청 태그 ──────────────────
                      Wrap(
                        spacing: 6, runSpacing: 6,
                        children: post.tags.map((t) => Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(20)),
                          child: Text(t, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary)),
                        )).toList(),
                      ),
                      // 정렬 버튼이 있으면 그 줄이 44로 커지므로 위아래 간격을 그만큼 줄여 배치를 같게 둔다
                      SizedBox(height: post.bids.length > 1 ? 12 : 24),

                      // ── 입찰 견적 섹션 ─────────────
                      Row(
                        key: _bidsKey,
                        children: [
                          Text(!_isOwner && isHostMode ? '사장님 견적' : '사장님 제안', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(10)),
                            child: Text('${post.bids.length}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: AppColors.primary)),
                          ),
                          const Spacer(),
                          if (post.bids.length > 1)
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => setState(() => _byRating = !_byRating),
                              // 글자 높이(17)만 눌려 빗나가기 쉬웠다 → 높이 44, 왼쪽 여백까지 터치 영역
                              child: SizedBox(
                                height: 44,
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 16),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.swap_vert_rounded, size: 16, color: AppColors.mid),
                                      const SizedBox(width: 2),
                                      Text(_byRating ? '평점순' : '최저가순', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      SizedBox(height: post.bids.length > 1 ? 0 : 12),
                      if (post.bids.isNotEmpty) _buildBudgetBar(post),
                      if (post.bids.isEmpty && _isOwner && post.isOpen)
                        _buildWaitingPanel(post)
                      else if (post.bids.isEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 32),
                          child: Column(
                            children: [
                              Container(
                                width: 56, height: 56,
                                decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border, width: 1.5)),
                                child: const Icon(Icons.hourglass_empty_rounded, size: 26, color: AppColors.light),
                              ),
                              const SizedBox(height: 12),
                              Text(!_isOwner && isHostMode ? '아직 견적이 없어요' : '아직 제안이 없어요', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark)),
                              const SizedBox(height: 4),
                              // 모집 중인 내 요청은 위의 진행 상황 패널 — 여기는 남의 요청이거나 마감된 내 요청
                              Text(_isOwner ? '제안 없이 마감된 요청이에요' : (isHostMode ? '첫 견적을 보내보세요' : '사장님의 제안을 기다리는 요청이에요'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        )
                      else
                        // 최저가순(기본) 또는 평점순 — 최저가 표시는 정렬과 관계없이 가장 싼 제안에 붙는다
                      ...(() {
                        final byPrice = [...post.bids]..sort((a, b) => parseWon(a.price).compareTo(parseWon(b.price)));
                        final cheapest = byPrice.first.id;
                        final sorted = _byRating
                            ? ([...post.bids]..sort((a, b) {
                                final r = _hostRating(b).compareTo(_hostRating(a));
                                return r != 0 ? r : parseWon(a.price).compareTo(parseWon(b.price));
                              }))
                            : byPrice;
                        return sorted.asMap().entries.map((e) => _buildBidCard(e.key, e.value, cheapest: e.value.id == cheapest));
                      })(),

                      const SizedBox(height: 100),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // ── 하단 버튼 ────────────────────────────
          Positioned(
            bottom: 0, left: 0, right: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
              decoration: BoxDecoration(
                color: AppColors.surface,
                border: const Border(top: BorderSide(color: AppColors.border)),
                boxShadow: [BoxShadow(color: Colors.black.withAlpha(15), blurRadius: 16, offset: const Offset(0, -4))],
              ),
              child: Row(
                children: [
                  // 내 요청은 찜할 이유가 없다 (마이 > 내 요청에서 본다)
                  if (!_isOwner) GestureDetector(
                    onTap: () => _toggleWish(),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 52, height: 52,
                      decoration: BoxDecoration(
                        color: _isWished ? AppColors.primary3 : AppColors.bg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _isWished ? AppColors.primary : AppColors.border, width: 1.5),
                      ),
                      child: Icon(_isWished ? Icons.bookmark : Icons.bookmark_border_rounded, color: _isWished ? AppColors.primary : AppColors.light, size: 22),
                    ),
                  ),
                  // 견적을 보낸 호스트는 이 글의 채팅방으로 바로 간다
                  if (!_isOwner && _myBid(post) != null && widget.onNavigateToChat != null) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: '채팅하기',
                      onPressed: () => widget.onNavigateToChat?.call(post.authorName, postId: post.id),
                      icon: const Icon(Icons.chat_bubble_outline_rounded, color: AppColors.primary),
                      style: IconButton.styleFrom(
                        fixedSize: const Size(52, 52),
                        backgroundColor: AppColors.primary3,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ],
                  if (!_isOwner) const SizedBox(width: 10),
                  Expanded(
                    child: post.isOpen && !_isOwner && _myBid(post) != null
                      // ── 내가 견적을 보낸 글: 수락 전까지 고칠 수 있다 ──────
                      ? OutlinedButton(
                          onPressed: () => _editMyQuote(_myBid(post)!),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            side: const BorderSide(color: AppColors.primary, width: 1.5),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          child: Text('보낸 견적 ${_myBid(post)!.price} · 수정', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.primary)),
                        )
                      : _isOwner && !post.isOpen && post.bids.any((b) => b.status == 'ACCEPTED')
                      // ── 제안을 수락한 내 요청: 다음 할 일은 예약·결제. 다시 요청은 옆에 작게 ──────
                      ? Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () {
                                  widget.onBack();
                                  requestAgain.value = (category: post.cat, prefill: prefillFromPost(post));
                                },
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(52),
                                  side: const BorderSide(color: AppColors.border, width: 1.5),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                child: const FittedBox(fit: BoxFit.scaleDown, child: Text('다시 요청', maxLines: 1, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.mid))), // 큰 글씨에서 "다시 요/청"으로 끊기지 않게
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: ElevatedButton(
                                onPressed: () {
                                  widget.onBack();
                                  openMySubPage.value = 'reservations';
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  minimumSize: const Size.fromHeight(52),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                  elevation: 0,
                                ),
                                child: const Text('예약 내역 보기', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white)),
                              ),
                            ),
                          ],
                        )
                      : _isOwner && !acceptsBids(post) // 이용일이 지난 모집 중 요청도 — 서버가 수락을 막으니 "최저가 수락" 대신 새 날짜로 다시 요청
                      // ── 끝난 내 요청: 같은 조건으로 새 요청서를 연다 (정기 모임) ──────
                      ? OutlinedButton.icon(
                          onPressed: () {
                            widget.onBack();
                            requestAgain.value = (category: post.cat, prefill: prefillFromPost(post));
                          },
                          icon: const Icon(Icons.replay_rounded, size: 18, color: AppColors.primary),
                          label: const Text('같은 조건으로 다시 요청', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.primary)),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            side: const BorderSide(color: AppColors.primary, width: 1.5),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        )
                      : !_isOwner && _myBid(post)?.status == 'ACCEPTED'
                      // ── 내 견적이 수락된 글: 다음 할 일은 받은 예약 확인 (견적 수락 알림이 여기로 온다) ──────
                      ? ElevatedButton.icon(
                          onPressed: () {
                            widget.onBack();
                            openMySubPage.value = 'hostReservations';
                          },
                          icon: const Icon(Icons.event_available_rounded, size: 18, color: Colors.white),
                          label: const Text('수락됐어요 · 받은 예약 보기', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.successGreen,
                            minimumSize: const Size.fromHeight(52),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            elevation: 0,
                          ),
                        )
                      : !_isOwner && _myBid(post) == null && myRejectedQuotePosts.contains(post.id)
                      // ── 내 견적이 거절된 글: 서버가 두 번째 견적을 받지 않으니 "견적 보내기"를 다시 보여주지 않는다 ──────
                      ? Container(
                          height: 52,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14)),
                          child: const Text('보낸 견적이 거절됐어요', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.mid)),
                        )
                      : !post.isOpen || (!_isOwner && (daysLeftOf(post) ?? 0) < 0)
                      // ── 마감됐거나 이미 견적을 보낸 글: 더 할 수 있는 일이 없다 ──────
                      ? Container(
                          height: 52,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14)),
                          child: Text(
                            _myBid(post) != null && post.bids.any((b) => b.status == 'ACCEPTED')
                                ? '다른 사장님의 견적이 선택됐어요' // 내 견적은 수락되지 않았다
                                : _myBid(post) != null ? '견적을 보냈어요 · ${_myBid(post)!.price}' : '마감된 요청이에요',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.mid),
                          ),
                        )
                      : !_isOwner && ApiService.myServiceCategories().isEmpty
                      // ── 남의 게시글 + 서비스가 없는 손님: 누르면 막히는 "견적 보내기" 대신 사장님이 되는 길을 안내 ──────
                      // (팀 테스트 11/11: 손님에게도 견적 보내기가 보여 사장님·손님 구분이 헷갈렸다)
                      ? Container(
                          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                          decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border, width: 1.5)),
                          child: Row(children: [
                            const Icon(Icons.storefront_rounded, size: 20, color: AppColors.mid),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('다른 손님의 요청이에요', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
                                  SizedBox(height: 2),
                                  Text('사장님이라면 서비스를 등록하고 제안을 보낼 수 있어요', style: TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                Navigator.of(context).popUntil((r) => r.isFirst);
                                openMySubPage.value = 'hostServices';
                              },
                              child: const Text('사장님 시작', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
                            ),
                          ]),
                        )
                      : !_isOwner && !isHostMode
                      // ── 남의 게시글 + 손님 모드인 겸용 계정: 손님 화면에는 견적 버튼을 두지 않고 사장님 모드로 가는 길만 (Q312) ──────
                      // (손님 모드에서 견적을 보내면 채팅방은 사장님 모드에만 생겨 어디 갔는지 몰랐다)
                      ? Container(
                          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                          decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border, width: 1.5)),
                          child: Row(children: [
                            const Icon(Icons.storefront_rounded, size: 20, color: AppColors.mid),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('다른 손님의 요청이에요', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
                                  SizedBox(height: 2),
                                  Text('견적은 사장님 모드에서 보내요', style: TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: () => setHostMode(true),
                              child: const Text('사장님 모드로', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
                            ),
                          ]),
                        )
                      : !_isOwner
                      // ── 남의 게시글일 때: 호스트로서 견적 제출하기 ──────
                      ? ElevatedButton(
                          onPressed: _openQuoteSheet,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            minimumSize: const Size.fromHeight(52),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            elevation: 0,
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.receipt_long_rounded, size: 18, color: Colors.white),
                              SizedBox(width: 8),
                              Text('이 요청에 견적 보내기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
                            ],
                          ),
                        )
                      : post.bids.isNotEmpty
                      // ── 내 게시글 + 입찰 있을 때: 최저가 수락 CTA ──────
                      ? Builder(builder: (_) {
                          final sorted = [...post.bids]..sort((a, b) {
                            final pa = int.tryParse(a.price.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
                            final pb = int.tryParse(b.price.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
                            return pa.compareTo(pb);
                          });
                          final top = sorted.first;
                          return ElevatedButton(
                            onPressed: () => _showBidAcceptSheet(top),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.successGreen,
                              minimumSize: const Size.fromHeight(52),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              elevation: 0,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.check_circle_rounded, size: 18, color: Colors.white),
                                const SizedBox(width: 8),
                                Text('최저가 수락 ${top.price}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white)),
                              ],
                            ),
                          );
                        })
                      // ── 내 게시글 + 입찰 없을 때: 아직 아무에게도 직접 안 보냈으면 보내기, 보냈으면 대기 안내 ──
                      : nudgedFor(post.id).isEmpty && nudgeRemaining(post) > 0
                          ? ElevatedButton.icon(
                              onPressed: () => _nudgeHosts(post),
                              icon: const Icon(Icons.send_rounded, size: 18),
                              label: const Text('맞는 사장님께 내 요청 보내기', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
                              style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                            )
                          : Container(
                              height: 52,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14)),
                              child: Text(
                                nudgedFor(post.id).isEmpty ? '사장님의 제안을 기다리는 중이에요' : '사장님 ${nudgedFor(post.id).length}곳에 보냈어요 · 제안을 기다리는 중',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.mid),
                              ),
                            ),
                  ),
                ],
              ),
            ),
          ),
        ],
      )),
      ), // Scaffold
    ); // PopScope
  }

  Widget _buildCondRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Container(width: 30, height: 30, decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(8)), child: Icon(icon, size: 15, color: AppColors.primary)),
        const SizedBox(width: 10),
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
        const SizedBox(width: 12),
        Expanded(child: Text(value, textAlign: TextAlign.right, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark))),
      ],
    );
  }

  /// 단체 모임은 1인당 금액으로 비교한다
  String? _perPerson(BidItem bid) {
    final people = int.tryParse(_post.count.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
    final price = parseWon(bid.price);
    if (people < 2 || price <= 0) return null;
    return '1인 약 ₩${formatWon(((price / people) / 100).round() * 100)}';
  }

  /// 제안한 사장님의 평판과 서비스 — 금액만으로 고르지 않게 한다
  Widget _buildHostInfo(BidItem bid) {
    final service = _bidService(bid);
    if (service == null) return const SizedBox.shrink();
    final reviews = int.tryParse(service.reviewCount) ?? 0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openBidService(bid),
      child: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(
          children: [
            if (reviews == 0)
              const Text('신규', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary))
            else ...[
              const Icon(Icons.star_rounded, size: 14, color: AppColors.yellow),
              const SizedBox(width: 2),
              Text('${service.score} ($reviews)', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
            ],
            const SizedBox(width: 8),
            // 서비스 이름은 카드 머리로 올렸다 — 여기는 누가 운영하는지 (가입 이름)
            Expanded(child: Text('사장님 ${bid.hostName}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600))),
            const Text('서비스 보기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
            const Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.primary),
          ],
        ),
      ),
    );
  }

  /// 맞는 사장님께 요청 보내기 시트 → 보냈으면 알려 준다
  Future<void> _nudgeHosts(PostData post) async {
    final n = await showNudgeHostsSheet(context, post);
    if (n == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(n > 0 ? '사장님 $n곳에 내 요청을 보냈어요. 제안이 오면 바로 알려 드릴게요' : '알림을 받을 수 있는 사장님이 없었어요. 요청 보드에서는 계속 보여요'),
      behavior: SnackBarBehavior.floating,
      backgroundColor: n > 0 ? AppColors.green : AppColors.orange,
    ));
  }

  /// 제안을 기다리는 내 요청 — 전에는 모래시계와 "사장님들이 보고 있어요" 한 줄뿐이라,
  /// 실서버에서 첫 제안을 기다리는 몇 분이 멈춘 화면처럼 보였다. 지금 어디까지 왔는지와
  /// 손님이 할 수 있는 일(맞는 사장님께 직접 보내기)을 보여 준다
  Widget _buildWaitingPanel(PostData post) {
    final me = UserSession.instance.userId;
    final hostCount = {
      for (final s in kServices)
        if (s.category == post.cat && (me == null || s.hostId != me)) s.hostId ?? s.hostName,
    }.length;
    final sent = nudgedFor(post.id).length;
    final left = nudgeRemaining(post);
    Widget step(bool done, String title, String sub, {bool now = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 24, height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? AppColors.green : (now ? AppColors.primary3 : AppColors.surface),
                  border: Border.all(color: done ? AppColors.green : (now ? AppColors.primary : AppColors.border), width: 1.5),
                ),
                child: done
                    ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
                    : now
                        ? const Icon(Icons.more_horiz_rounded, size: 15, color: AppColors.primary)
                        : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: done || now ? AppColors.dark : AppColors.mid)),
                    const SizedBox(height: 2),
                    Text(keepWords(sub), style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600, height: 1.4)),
                  ],
                ),
              ),
            ],
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                step(true, '요청을 올렸어요',
                    hostCount > 0 ? '${post.cat} 사장님 $hostCount곳이 요청 보드에서 볼 수 있어요' : '${post.cat} 사장님들이 요청 보드에서 볼 수 있어요'),
                if (sent > 0)
                  step(true, '사장님 $sent곳에 직접 보냈어요', '사장님 폰에 내 요청 알림이 갔어요')
                else if (left > 0)
                  step(false, '맞는 사장님께 직접 보내기', '기다리기만 하는 것보다 제안이 빨리 와요', now: true),
                step(false, '첫 제안 기다리는 중', '제안이 오면 알림과 함께 이 화면에 바로 나타나요', now: sent > 0 || left == 0),
                // 처음 보내기는 아래 고정 버튼 — 보낸 뒤에는 남은 곳에 더 보낼 수 있게 여기에
                if (left > 0 && sent > 0) ...[
                  const SizedBox(height: 2),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _nudgeHosts(post),
                      icon: const Icon(Icons.send_rounded, size: 18),
                      label: Text('다른 사장님께도 보내기 · $left곳', style: const TextStyle(fontWeight: FontWeight.w900)),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    ),
                  ),
                ],
              ],
            ),
          ),
          // 기다리기만 하지 않게 — 같은 카테고리 서비스를 바로 둘러보고 예약·찜할 수 있다
          _buildWhileWaiting(post),
        ],
      ),
    );
  }

  /// 제안을 기다리는 동안 — 같은 카테고리에서 평점 높은 서비스 3곳. 눌러서 바로 예약하거나 찜할 수 있다
  Widget _buildWhileWaiting(PostData post) {
    final me = UserSession.instance.userId;
    final mine = ApiService.isMockMode ? ApiService.mockMyServiceIds : const <String>{};
    final list = kServices
        .where((s) => s.category == post.cat && !mine.contains(s.id) && (me == null || s.hostId != me) && !myRejectedHostIds.contains(s.hostId))
        .toList()
      ..sort((a, b) => (double.tryParse(b.score) ?? 0).compareTo(double.tryParse(a.score) ?? 0));
    if (list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('기다리는 동안 ${post.cat} 둘러보기', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.dark)),
          const SizedBox(height: 4),
          const Text('마음에 드는 곳은 바로 예약하거나 찜해 둘 수 있어요', style: TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          for (final s in list.take(3))
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).push(SlideRoute(page: ServiceDetailPage(
                item: s,
                onBack: () => Navigator.of(context).pop(),
                onRequestQuote: () => Navigator.of(context).pop(),
                onNavigateToChat: widget.onNavigateToChat,
              ))),
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
                          const SizedBox(height: 2),
                          Text(
                            '${s.location} · ${(int.tryParse(s.reviewCount) ?? 0) == 0 ? '신규' : '★${s.score}'}',
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(s.price, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.primary)),
                    const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.light),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // 내 예산 대비 절약률
  int _savedPct(BidItem bid) {
    final budget = parseWon(widget.post.budget);
    final price = parseWon(bid.price);
    if (budget <= 0 || price <= 0 || price >= budget) return 0;
    return ((budget - price) * 100 / budget).round();
  }

  // "내 예산 vs 최저 제안" 한 줄 요약
  Widget _buildBudgetBar(PostData post) {
    final budget = parseWon(post.budget);
    final low = lowestBidOf(post);
    if (budget <= 0 || low <= 0) return const SizedBox.shrink();
    final ratio = (low / budget).clamp(0.0, 1.0).toDouble();
    final saved = low < budget ? ((budget - low) * 100 / budget).round() : 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 보통은 한 줄 양 끝, 작은 폰·큰 글씨로 모자라면 예산이 다음 줄로 (전에는 오른쪽으로 넘쳤다)
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 2,
              children: [
                Text('최저 ${wonShort(low)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.dark)),
                // 사장님이 볼 때는 손님의 예산이다
                Text('${_isOwner ? '내' : '손님'} 예산 ${wonShort(budget)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Stack(
            children: [
              Container(height: 8, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4))),
              FractionallySizedBox(
                widthFactor: ratio,
                child: Container(height: 8, decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(4))),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(saved > 0 ? (_isOwner ? '예산보다 $saved% 아낄 수 있어요' : (isHostMode ? '최저 견적이 예산보다 $saved% 낮아요' : '최저 제안이 예산보다 $saved% 낮아요')) : (!_isOwner && isHostMode ? '예산 수준의 견적이에요' : '예산 수준의 제안이에요'),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: saved > 0 ? AppColors.successGreen : AppColors.mid)),
        ],
      ),
    );
  }

  /// 제안한 사장님의 서비스 — 이 요청과 같은 카테고리를 먼저 (펜션·버스를 둘 다 가진 사장님이면 펜션 요청엔 펜션)
  void _openBidService(BidItem bid) {
    final service = _bidService(bid);
    if (service == null) return;
    Navigator.of(context).push(SlideRoute(page: ServiceDetailPage(
      item: service,
      onBack: () => Navigator.of(context).pop(),
      onRequestQuote: () => Navigator.of(context).pop(),
      onNavigateToChat: widget.onNavigateToChat,
    )));
  }

  ServiceItem? _bidService(BidItem bid) {
    final hosts = kServices.where((s) => bid.hostId != null ? s.hostId == bid.hostId : s.hostName == bid.hostName);
    return hosts.where((s) => s.category == _post.cat).firstOrNull ?? hosts.firstOrNull;
  }

  /// 제안한 사장님 서비스의 평점 — 리뷰가 없으면 0 (평점순에서 뒤로)
  double _hostRating(BidItem bid) {
    final service = _bidService(bid);
    if (service == null || (int.tryParse(service.reviewCount) ?? 0) == 0) return 0;
    return double.tryParse(service.score) ?? 0;
  }

  Widget _buildBidCard(int index, BidItem bid, {required bool cheapest}) {
    final isTop = cheapest;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isTop ? bid.color.withAlpha(102) : AppColors.border, width: isTop ? 2 : 1.5),
      ),
      child: Column(
        children: [
          // ── 헤더 ────────────────────────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: bid.color.withAlpha(26),
              borderRadius: const BorderRadius.only(topLeft: Radius.circular(14), topRight: Radius.circular(14)),
            ),
            child: Row(
              children: [
                Container(
                  width: 26, height: 26,
                  decoration: BoxDecoration(color: isTop ? bid.color : AppColors.border, borderRadius: BorderRadius.circular(8)),
                  // 이모지 글꼴이 없는 웹에서도 보이게 1위는 아이콘으로, 나머지 순위는 연회색 위라 진한 글자로
                  child: Center(child: isTop
                      ? const Icon(Icons.emoji_events_rounded, color: Colors.white, size: 16)
                      : Text('${index + 1}', style: const TextStyle(color: AppColors.mid, fontSize: 11, fontWeight: FontWeight.w900))),
                ),
                const SizedBox(width: 8),
                // 제안은 모두 사장님이 보내므로 "사장님" 배지는 빼고 그 자리를 이름에 준다 (큰 글씨에서 "청주 숲…"으로 잘렸다)
                // 이름+배지를 한 칸으로 묶는다 — 전에는 이름(Flexible)과 Spacer가 남는 폭을 반씩 나눠 자리가 있는데도 "의림지…"로 잘렸다
                Expanded(child: Row(children: [
                // 손님이 고르는 건 장소라 서비스 이름을 머리에 — 서버의 제안자 이름은 사장님 개인 가입 이름이라
                // ("김철수") 어떤 곳인지 알 수 없었다(11/14 사용성). 서비스를 못 찾으면 이름 그대로
                Flexible(child: Text(_bidService(bid)?.title ?? bid.hostName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark))),
                if (isTop) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: AppColors.green3, borderRadius: BorderRadius.circular(6)),
                    child: const Text('최저가', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: AppColors.successGreen)),
                  ),
                ],
                // 어느 제안을 수락했는지 — 마감된 요청을 다시 볼 때 알 수 있게
                if (bid.status == 'ACCEPTED') ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(6)),
                    child: const Text('수락함', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                ],
                ])),
                const SizedBox(width: 8),
                Text(bid.time, style: const TextStyle(fontSize: 10, color: AppColors.light, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          // ── 본문 ────────────────────────────────
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(bid.message, style: const TextStyle(fontSize: 12, color: AppColors.mid, height: 1.5, fontWeight: FontWeight.w500)),
                const SizedBox(height: 12),
                // 가격 + 버튼 행
                Row(
                  children: [
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(!_isOwner && isHostMode ? '견적가' : '제안가', style: const TextStyle(fontSize: 10, color: AppColors.mid, fontWeight: FontWeight.w600)),
                        Row(
                          children: [
                            Text(bid.price, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: bid.color)),
                            if (_savedPct(bid) > 0) ...[
                              const SizedBox(width: 6),
                              Text('-${_savedPct(bid)}%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: AppColors.successGreen)),
                            ],
                          ],
                        ),
                        if (_perPerson(bid) != null) ...[
                          const SizedBox(height: 2),
                          Text(_perPerson(bid)!, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w700)),
                        ],
                      ],
                    )),
                    // 어떤 곳인지 한눈에 — 사장님 서비스의 대표 사진 (글자만 있던 제안 카드가 실제 장소처럼 보인다). 누르면 서비스 상세
                    if (_bidService(bid)?.imageUrl case final url?)
                      GestureDetector(
                        onTap: () => _openBidService(bid),
                        child: Container(
                          width: 76,
                          height: 76,
                          margin: const EdgeInsets.only(left: 10),
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14)),
                          child: AppImage(url),
                        ),
                      ),
                  ],
                ),
                _buildHostInfo(bid),
                // 버튼은 가격 아래 줄에 둔다 — 한 줄에 다 넣으면 폭이 모자란다
                if (_isOwner) ...[
                  const SizedBox(height: 10),
                  // 큰 글씨·좁은 화면에서는 다음 줄로 (버튼 셋이 한 줄에 안 들어갈 수 있다). 폭을 채워야 오른쪽 정렬이 된다
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      // 채팅하기
                      if (widget.onNavigateToChat != null)
                        OutlinedButton(
                          onPressed: () {
                            widget.onBack();
                            widget.onNavigateToChat?.call(bid.hostName, postId: widget.post.id);
                          },
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            side: BorderSide(color: bid.color, width: 1.5),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Text('채팅하기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: bid.color)),
                        ),
                      if (acceptsBids(_post)) ...[ // 이용일이 지난 요청은 서버가 수락을 막는다("일정이 이미 지난 요청") — 버튼을 보이지 않는다
                      // 견적 거절 — 전에는 ✕ 아이콘(이름 "닫기")만 있어 카드를 닫는 버튼처럼 보였다
                      TextButton(
                        onPressed: () => _confirmRejectBid(bid),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          backgroundColor: AppColors.bg,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('거절', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.mid)),
                      ),
                      // 견적 수락 — 카드마다 같은 이름 "수락하기", 최저가 카드는 색으로만 강조 (Q328)
                      ElevatedButton(
                        onPressed: () => _showBidAcceptSheet(bid),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isTop ? bid.color : AppColors.bg,
                          foregroundColor: isTop ? Colors.white : AppColors.mid,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          elevation: 0,
                          side: isTop ? BorderSide.none : const BorderSide(color: AppColors.border, width: 1.5),
                        ),
                        child: Text('수락하기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: isTop ? Colors.white : AppColors.mid)),
                      ),
                      ],
                    ],
                  ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── 견적 거절 ────────────────────────────────
  final _rejecting = <String>{};

  void _confirmRejectBid(BidItem bid) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('제안 거절', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Text('${bid.hostName}의 ${bid.price} 제안을 거절할까요?\n사장님께 거절 알림이 가고, 이 제안은 목록에서 사라져요.', style: const TextStyle(fontSize: 13, color: AppColors.mid, height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700))),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              if (!_rejecting.add(bid.id)) return; // 같은 제안을 두 번 거절하면 두 번째는 서버 오류였다
              try {
                await runWithProgress(context, () => ApiService.rejectQuote(bid.id), label: '제안을 거절하고 있어요');
              } catch (e) {
                _rejecting.remove(bid.id);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(ApiService.errorMessage(e, fallback: '제안 거절에 실패했어요')),
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: AppColors.orange,
                  duration: const Duration(seconds: 2),
                ));
                return;
              }
              if (!mounted) return;
              setState(() {
                // 제안 수(bidCount)까지 줄인 새 글로 바꾼다 — 목록에서 빼기만 하면 홈 진행 카드·내 요청 목록에 "제안 1개"가 남았다
                final updated = _post.copyWith(bids: _post.bids.where((b) => b.id != bid.id).toList());
                final i = kPosts.indexWhere((p) => p.id == updated.id);
                if (i >= 0) kPosts[i] = updated;
                if (ApiService.isMockMode) ApiService.mockPutPost(updated);
                if (bid.hostId != null) myRejectedHostIds.add(bid.hostId!);
              });
              postsRevision.value++;
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('제안을 거절했어요'),
                behavior: SnackBarBehavior.floating,
                backgroundColor: AppColors.mid,
                duration: Duration(seconds: 2),
              ));
            },
            child: const Text('거절하기', style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
  }

  // ── 호스트: 이 요청에 견적 제출 바텀시트 ─────────────────────
  Future<void> _showSubmitQuoteSheet() async {
    final saved = await showQuoteSheet(context, postId: widget.post.id);
    if (!saved) return;
    try {
      await _refreshPosts();
    } catch (_) {}
    if (!mounted) return;
    setState(() {});
    _showQuoteSent();
  }

  /// 사장님이 견적을 보낸 순간 — 전에는 2초 스낵바뿐이었다(시연 2단계의 끝). 보낸 금액과 지금 경쟁 위치,
  /// 손님에게 알림이 갔다는 것과 열린 채팅방으로 바로 가는 길을 보여 준다
  void _showQuoteSent() {
    final mine = _myBid(_post);
    final others = _post.bids.where((b) => b != mine).map((b) => parseWon(b.price)).where((p) => p > 0).toList();
    final myPrice = mine == null ? 0 : parseWon(mine.price);
    final lowest = myPrice > 0 && (others.isEmpty || myPrice <= others.reduce((a, b) => a < b ? a : b));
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
                decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(20)),
                child: const Icon(Icons.send_rounded, color: AppColors.primary, size: 30),
              ),
              const SizedBox(height: 16),
              const Text('견적을 보냈어요!', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: AppColors.dark)),
              if (mine != null) ...[
                const SizedBox(height: 10),
                Text(mine.price, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.primary)),
                if (lowest) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: AppColors.green3, borderRadius: BorderRadius.circular(8)),
                    child: Text(others.isEmpty ? '첫 견적이에요' : '지금 가장 낮은 견적이에요', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.successGreen)),
                  ),
                ],
              ],
              const SizedBox(height: 10),
              Text(keepWords('손님에게 알림이 갔어요.\n열린 채팅방에서 일정을 맞춰 보세요.'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: AppColors.mid, height: 1.6)),
            ],
          ),
        ),
        actions: [
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(ctx),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                child: const Text('확인', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.mid)),
              ),
            ),
            if (widget.onNavigateToChat != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    widget.onNavigateToChat?.call(_post.authorName, postId: _post.id);
                  },
                  style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                  // 작은 폰·큰 글씨에서 "채팅방 / 열기" 두 줄로 꺾였다 — 한 줄에 맞춰 줄인다
                  child: const FittedBox(fit: BoxFit.scaleDown, child: Text('채팅방 열기', maxLines: 1, style: TextStyle(fontWeight: FontWeight.w900))),
                ),
              ),
            ],
          ]),
        ],
      ),
    );
  }

  Future<void> _afterQuoteSaved(String message) async {
    // 내 견적이 글에 바로 보이게 — 실패해도 저장은 끝났다
    try {
      await _refreshPosts();
    } catch (_) {}
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.successGreen,
      duration: const Duration(seconds: 2),
    ));
  }

  Future<void> _editMyQuote(BidItem bid) async {
    final saved = await showQuoteSheet(context, postId: widget.post.id, quoteId: bid.id, price: parseWon(bid.price), description: bid.message);
    if (saved) await _afterQuoteSaved('견적을 수정했어요');
  }

  // ── 견적 수락 확인 바텀시트 ─────────────────────
  void _showBidAcceptSheet(BidItem bid) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 28),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 20),
            Row(
              children: [
                // 무엇을 수락하는지 — 사장님 서비스 사진이 있으면 그 사진(52), 없으면 제안서 아이콘
                Container(width: 52, height: 52, clipBehavior: Clip.antiAlias, decoration: BoxDecoration(color: bid.color.withAlpha(38), borderRadius: BorderRadius.circular(14)),
                    child: switch (_bidService(bid)?.imageUrl) { final url? => AppImage(url), _ => Icon(Icons.receipt_long_rounded, color: bid.color, size: 22) }),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(bid.hostName, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
                      Text(bid.badge, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // 견적 요약
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border, width: 1.5)),
              child: Column(
                children: [
                  // 무엇을 수락하는지 — 금액·1인당·이용일 (전에는 머리에 이미 있는 사장님 이름과 뜻 없는 "등록: 사장님"이 있었다)
                  _buildAcceptRow('제안 금액', bid.price, highlight: true),
                  if (_perPerson(bid) case final perPerson?) ...[
                    const Divider(height: 16, color: AppColors.border),
                    _buildAcceptRow('1인당', perPerson.replaceFirst('1인 ', '')),
                  ],
                  if (scheduleLabel(_post.schedule).isNotEmpty) ...[
                    const Divider(height: 16, color: AppColors.border),
                    _buildAcceptRow('이용일', scheduleLabel(_post.schedule)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.green3, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.green.withAlpha(76))),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, size: 14, color: AppColors.successGreen),
                  const SizedBox(width: 8),
                  // 수락하면 서버가 요청을 마감하고 예약을 만든다(QuoteService.acceptQuote) — 다른 제안은 더 고를 수 없게 된다는 걸 미리 알린다
                  Expanded(child: Text(keepWords(
                    '수락하면 예약이 잡히고 요청은 마감돼요. 결제까지 마치면 예약이 끝나요.'
                    '${_post.bids.length > 1 ? '\n다른 제안 ${_post.bids.length - 1}개는 더 이상 고를 수 없어요.' : ''}'),
                    style: const TextStyle(fontSize: 11, color: AppColors.successGreen, fontWeight: FontWeight.w600, height: 1.5),
                  )),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), side: const BorderSide(color: AppColors.border, width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                    child: const Text('취소', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      _confirmBidAccept(bid);
                    },
                    style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: AppColors.successGreen, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 0),
                    child: const Text('제안 수락 ✓', style: TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAcceptRow(String label, String value, {bool highlight = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
        const SizedBox(width: 12),
        Flexible(child: Text(value, textAlign: TextAlign.right, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: highlight ? 16 : 13, fontWeight: FontWeight.w900, color: highlight ? AppColors.primary : AppColors.dark))),
      ],
    );
  }

  bool _accepting = false; // 수락 버튼을 두 번 눌러도 한 번만 처리

  Future<void> _confirmBidAccept(BidItem bid) async {
    if (_accepting) return;
    _accepting = true;
    // ✅ 견적 수락 — 백엔드가 자동으로 채팅방 생성 + 게시글 마감 처리
    // 수락 + 목록 새로고침(마감 반영)까지 진행 표시 — 실서버에서 몇 초 걸려 그동안 멈춘 것처럼 보였다
    try {
      await runWithProgress(context, () async {
        await ApiService.acceptQuote(bid.id);
        // 수락하면 서버가 글을 마감한다 — 이 화면과 목록에 바로 반영 (새로고침이 실패해도 홈 진행 카드·예약은 다시 받게 신호는 보낸다)
        try {
          await _refreshPosts();
        } catch (_) {
          postsRevision.value++;
        }
      }, label: '제안을 수락하고 있어요');
    } catch (e) {
      _accepting = false;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ApiService.errorMessage(e, fallback: '제안 수락에 실패했어요')),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: const Duration(seconds: 3),
      ));
      return;
    }
    if (!mounted) return;
    // ✅ 찜 목록에서 제거 (수락 완료)
    if (_isWished) ApiService.removePostWish(widget.post.id);
    final next = Set<String>.from(wishedPostIds.value)..remove(widget.post.id);
    wishedPostIds.value = next;
    if (!mounted) return;
    setState(() {});
    // ✅ 수락 안내 다이얼로그
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: ConfettiBurst(origin: const Alignment(0, -0.7), child: Column( // 수락은 이 앱에서 가장 큰 순간 — 색종이와 짧은 진동
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 64, height: 64, decoration: BoxDecoration(color: AppColors.green3, borderRadius: BorderRadius.circular(20)), child: const Icon(Icons.check_circle_rounded, color: AppColors.successGreen, size: 36)),
            const SizedBox(height: 16),
            const Text('제안을 수락했어요! 🎉', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.dark)),
            const SizedBox(height: 8),
            Text(keepWords('결제하면 예약이 마무리돼요.\n${bid.hostName}님과 채팅으로 일정을 조율할 수도 있어요.'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: AppColors.mid, height: 1.6)),
          ],
        )),
        actions: [
          // 수락 다음 할 일은 결제 — 전에는 "마이 > 예약 내역" 길 안내만 있고 버튼은 목록·채팅뿐이었다
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                widget.onBack();
                payTarget.value = widget.post.id;
                openMySubPage.value = 'reservations';
              },
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), elevation: 0),
              child: const Text('결제하러 가기', style: TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () { Navigator.pop(ctx); widget.onBack(); },
                  style: OutlinedButton.styleFrom(side: const BorderSide(color: AppColors.border), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  child: const Text('나중에', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    widget.onBack();
                    widget.onNavigateToChat?.call(bid.hostName, postId: widget.post.id);
                  },
                  style: OutlinedButton.styleFrom(side: const BorderSide(color: AppColors.primary), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  child: const Text('채팅하기', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
} // _PostDetailPageState

// ════════════════════════════════════════════════
// 2. 탐색 페이지 (SearchPage)
// ════════════════════════════════════════════════

// 더미 서비스 데이터 모델
