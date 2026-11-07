import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';

/// 호스트가 받은 리뷰 전체 — 서비스 여러 개의 리뷰를 한곳에서 본다
class HostReviewsPage extends StatefulWidget {
  final VoidCallback onBack;
  const HostReviewsPage({super.key, required this.onBack});

  @override
  State<HostReviewsPage> createState() => _HostReviewsPageState();
}

class _HostReviewsPageState extends State<HostReviewsPage> {
  List<(ReviewItem, String?)> _reviews = [];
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
      final reviews = await ApiService.fetchReceivedReviews();
      if (mounted) setState(() { _reviews = reviews; _loading = false; });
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
                  const Text('받은 리뷰', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
                ],
              ),
            ),
            Container(height: 1, color: AppColors.border),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_failed) return ErrorView(message: '리뷰를 불러오지 못했어요', onRetry: _load);
    if (_reviews.isEmpty) {
      return const Center(
        child: Text('아직 받은 리뷰가 없어요', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.mid)),
      );
    }
    final avg = _reviews.map((r) => r.$1.rating).reduce((a, b) => a + b) / _reviews.length;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: const EdgeInsets.all(18),
        children: [
          Row(
            children: [
              const Icon(Icons.star_rounded, size: 22, color: AppColors.yellow),
              const SizedBox(width: 4),
              Text(avg.toStringAsFixed(1), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.dark)),
              const SizedBox(width: 6),
              Text('리뷰 ${_reviews.length}개', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
            ],
          ),
          const SizedBox(height: 12),
          ..._reviews.map((r) => _buildCard(r.$1, r.$2)),
        ],
      ),
    );
  }

  Widget _buildCard(ReviewItem review, String? serviceTitle) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border, width: 1.5)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(review.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark))),
              ...List.generate(5, (i) => Icon(i < review.rating ? Icons.star_rounded : Icons.star_border_rounded, size: 13, color: AppColors.yellow)),
            ],
          ),
          const SizedBox(height: 2),
          Text([?serviceTitle, review.date].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600)),
          if (review.comment.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(review.comment, style: const TextStyle(fontSize: 12, color: AppColors.mid, height: 1.6, fontWeight: FontWeight.w500)),
          ],
        ],
      ),
    );
  }
}
