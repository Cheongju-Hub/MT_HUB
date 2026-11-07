import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';
import '../widgets/quote_sheet.dart';

const _kStatusLabel = {
  'PENDING': '대기중', 'ACCEPTED': '채택됨', 'REJECTED': '거절됨',
};
const _kStatusColor = {
  'PENDING': AppColors.orange, 'ACCEPTED': AppColors.successGreen, 'REJECTED': AppColors.light,
};

class HostQuotesPage extends StatefulWidget {
  final VoidCallback onBack;
  const HostQuotesPage({super.key, required this.onBack});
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
    }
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
      children: const [
        SizedBox(height: 100),
        Icon(Icons.receipt_long_outlined, size: 48, color: AppColors.light),
        SizedBox(height: 12),
        Center(child: Text('아직 보낸 견적이 없어요', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.mid))),
        SizedBox(height: 4),
        Center(child: Text('요청 보드에서 요청을 열고 "이 요청에 견적 보내기"를 눌러보세요', style: TextStyle(fontSize: 12, color: AppColors.light, fontWeight: FontWeight.w600))),
      ],
    );
  }

  Widget _buildCard(Map<String, dynamic> q) {
    final status = q['status'] as String? ?? 'PENDING';
    final statusColor = _kStatusColor[status] ?? AppColors.mid;
    return Container(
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
                child: Text(_kStatusLabel[status] ?? status, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: statusColor)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text('₩${formatWon(q['price'] as int? ?? 0)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.primary)),
          if ((q['description'] as String? ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(q['description'] as String, style: const TextStyle(fontSize: 12, color: AppColors.mid, height: 1.5)),
          ],
          // 게스트가 답하기 전까지 고칠 수 있다
          if (status == 'PENDING')
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () async {
                  final saved = await showQuoteSheet(context, postId: q['postId']?.toString(), quoteId: '${q['quoteId']}', price: q['price'] as int?, description: q['description'] as String?);
                  if (saved) await _load();
                },
                child: const Text('수정', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.primary)),
              ),
            ),
        ],
      ),
    );
  }
}
