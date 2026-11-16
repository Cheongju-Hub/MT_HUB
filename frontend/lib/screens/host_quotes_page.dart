import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../core/korean_text.dart';
import '../models/models.dart';
import '../models/reverse_data.dart' show openMySubPage;
import '../services/api_service.dart';
import '../widgets/common.dart';
import '../widgets/quote_sheet.dart';
import 'post_detail_page.dart';

const _kStatusLabel = {
  'PENDING': '답변 대기', 'ACCEPTED': '수락됨', 'REJECTED': '선택 안 됨', // 앱 전체가 "수락"이라 "채택" 대신
};
const _kStatusColor = {
  'PENDING': AppColors.orange, 'ACCEPTED': AppColors.successGreen, 'REJECTED': AppColors.light,
};

class HostQuotesPage extends StatefulWidget {
  final VoidCallback onBack;
  final void Function(String hostName, {String? postId})? onNavigateToChat; // 요청 상세에서 손님과 채팅
  const HostQuotesPage({super.key, required this.onBack, this.onNavigateToChat});
  @override
  State<HostQuotesPage> createState() => _HostQuotesPageState();
}

class _HostQuotesPageState extends State<HostQuotesPage> {
  List<Map<String, dynamic>> _quotes = [];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _failed = false; });
    try {
      final list = await ApiService.fetchMyQuotes();
      if (mounted) setState(() { _quotes = list; _loading = false; });
    } catch (_) {
      if (mounted) setState(() { _failed = true; _loading = false; });
      return;
    }
    await _ensurePosts();
  }

  /// 견적을 보낸 요청의 일정·인원을 보여주려고 요청글을 캐시에서 찾고, 없으면 한 번 받아온다
  Future<void> _ensurePosts() async {
    if (!_quotes.any((q) => _postOf(q) == null)) return;
    try {
      final fresh = await ApiService.fetchPosts();
      if (fresh.isEmpty) return; // 빈 결과로 홈 목록을 지우지 않는다
      kPosts
        ..clear()
        ..addAll(fresh);
      if (mounted) setState(() {});
    } catch (_) {} // 요청 정보가 없어도 견적 카드는 보인다
  }

  PostData? _postOf(Map<String, dynamic> q) => kPosts.where((p) => p.id == '${q['postId']}').firstOrNull;

  void _openPost(PostData post) {
    final toChat = widget.onNavigateToChat;
    Navigator.of(context).push(SlideRoute(page: PostDetailPage(
      post: post,
      onBack: () => Navigator.of(context).pop(),
      onNavigateToQuote: () => Navigator.of(context).pop(),
      onNavigateToChat: toChat == null ? null : (name, {postId}) {
        Navigator.of(context).pop();
        toChat(name, postId: postId);
      },
    ))).then((_) { if (mounted) _load(); }); // 상세에서 견적을 고쳤을 수 있다
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: AppColors.surface,
              padding: const EdgeInsets.fromLTRB(4, 8, 18, 8),
              child: Row(
                children: [
                  IconButton(
  tooltip: '뒤로',icon: const Icon(Icons.chevron_left, color: AppColors.mid, size: 26), onPressed: widget.onBack),
                  const Text('내가 보낸 견적', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
                ],
              ),
            ),
            Container(height: 1, color: AppColors.border),
            Expanded(
              child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _failed
                  ? ErrorView(message: '보낸 견적을 불러오지 못했어요', onRetry: _load)
                : _quotes.isEmpty
                  ? _buildEmpty()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                        padding: const EdgeInsets.all(18),
                        itemCount: _quotes.length,
                        itemBuilder: (_, i) => _buildCard(_quotes[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      children: [
        const SizedBox(height: 100),
        const Icon(Icons.receipt_long_outlined, size: 48, color: AppColors.light),
        const SizedBox(height: 12),
        const Center(child: Text('아직 보낸 견적이 없어요', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.mid))),
        const SizedBox(height: 4),
        // 긴 안내는 화면 끝에 붙지 않게 좌우 여백 + 가운데 정렬 (서비스 관리 빈 화면과 같게)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(keepWords('요청 보드에서 요청을 열고 "이 요청에 견적 보내기"를 눌러보세요'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600, height: 1.5)),
        ),
      ],
    );
  }

  Widget _buildCard(Map<String, dynamic> q) {
    final status = q['status'] as String? ?? 'PENDING';
    final post = _postOf(q);
    // 손님이 요청을 직접 마감하면 서버는 이 견적을 PENDING으로 둔다(다른 제안을 수락한 경우는 서버가 REJECTED로 바꿈) —
    // "답변 대기"로 두면 오지 않을 답을 기다리게 되니, 글 상태로 실제 결과를 보여 준다
    final closedForMe = status == 'PENDING' && post != null && !post.isOpen;
    final statusLabel = closedForMe
        ? (post.bids.any((b) => b.status == 'ACCEPTED') ? '다른 견적 선택됨' : '요청 마감')
        : _kStatusLabel[status] ?? status;
    final statusColor = closedForMe ? AppColors.light : _kStatusColor[status] ?? AppColors.mid;
    // 요청의 일정·인원·지역 — 어떤 모임에 보낸 견적인지 한눈에
    final summary = post == null ? '' : [post.schedule, post.count, post.loc].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: post == null ? null : () => _openPost(post),
      child: Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border, width: 1.5)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(q['postTitle'] as String? ?? '요청', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.dark)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: statusColor.withAlpha(31), borderRadius: BorderRadius.circular(20)),
                child: Text(statusLabel, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: statusColor)),
              ),
            ],
          ),
          if (summary.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(summary, maxLines: 2, overflow: TextOverflow.ellipsis, /* 큰 글씨에서 인원·지역이 잘렸다 */ style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 10),
          Text('₩${formatWon(q['price'] as int? ?? 0)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.primary)),
          if ((q['description'] as String? ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(q['description'] as String, style: const TextStyle(fontSize: 12, color: AppColors.mid, height: 1.5)),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              // 게스트가 답하기 전까지 고칠 수 있다
              if (status == 'PENDING' && !closedForMe)
                TextButton(
                  onPressed: () async {
                    final saved = await showQuoteSheet(context, postId: q['postId']?.toString(), quoteId: '${q['quoteId']}', price: q['price'] as int?, description: q['description'] as String?);
                    if (saved) await _load();
                  },
                  child: const Text('수정', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.primary)),
                ),
              // 수락된 견적의 다음 할 일 — 받은 예약에서 결제·일정 확인
              if (status == 'ACCEPTED')
                TextButton(
                  onPressed: () => openMySubPage.value = 'hostReservations',
                  child: const Text('받은 예약 보기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.successGreen)),
                ),
              if (post != null)
                TextButton(
                  onPressed: () => _openPost(post),
                  child: const Text('요청 보기 ›', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.mid)),
                ),
            ],
          ),
        ],
      ),
    ),
    );
  }
}
