import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/reverse_data.dart';
import '../services/api_service.dart';

// ════════════════════════════════════════════════
// 카테고리 화면 — 대략적인 시세를 보고, 내 조건을 올리러 간다
// ════════════════════════════════════════════════
class CategoryPage extends StatefulWidget {
  final String category;
  final VoidCallback onRequest; // "내 조건 올리기"
  const CategoryPage({super.key, required this.category, required this.onRequest});

  @override
  State<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends State<CategoryPage> {
  late final CatMeta _meta = catMeta(widget.category);
  String _sort = '인기순';
  PriceStats? _stats; // 서버 시세 (Mock은 샘플) — 없으면 표시하지 않는다
  List<Listing>? _realListings; // 등록된 실제 서비스 (Mock은 샘플 시세)

  // 실제 서비스에는 거리 정보가 없어 가까운순을 뺀다
  List<String> get _sortOptions => _realListings == null ? kSortOptions : kSortOptions.where((s) => s != '가까운순').toList();

  @override
  void initState() {
    super.initState();
    ApiService.fetchPriceStats(widget.category).then((s) { if (mounted) setState(() => _stats = s); }).catchError((_) {});
    if (!ApiService.isMockMode) {
      _realListings = kServices.map(listingFromService).toList();
      ApiService.fetchServices().then((list) { if (mounted && list.isNotEmpty) setState(() => _realListings = list.map(listingFromService).toList()); }).catchError((_) {});
    }
  }

  String _areaLabel(Listing l) => l.km > 0 ? '${l.area} · ${l.km.round()}km' : l.area;

  void _openListing(Listing l) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36, height: 4,
                  decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 18),
              Text(l.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
              const SizedBox(height: 4),
              Text(_areaLabel(l), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: AppColors.mid)),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(won(l.price), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: _meta.color, letterSpacing: -0.5)),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(l.unitLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.mid)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: l.chips.map((c) => _MiniChip(c, _meta)).toList(),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14)),
                child: const Text(
                  '이 금액은 참고용 시세예요. 내 조건을 올리면 사장님이 인원·날짜에 맞춰 직접 가격을 제안해요.',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.mid, height: 1.5),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    widget.onRequest();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _meta.color,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text('이 가격대로 제안 받기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;
    final list = listingsFor(widget.category, _sort, source: _realListings);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
  tooltip: '뒤로',
                      padding: EdgeInsets.zero,
                      alignment: Alignment.centerLeft,
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: AppColors.dark),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 44, height: 44,
                        decoration: BoxDecoration(color: _meta.tint, borderRadius: BorderRadius.circular(14)),
                        child: Icon(_meta.icon, color: _meta.color, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Text(_meta.name, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -1)),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (stats != null) _PriceBand(stats: stats, meta: _meta),
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _sortOptions.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final s = _sortOptions[i];
                        final on = s == _sort;
                        return GestureDetector(
                          onTap: () => setState(() => _sort = s),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: on ? AppColors.dark : AppColors.surface,
                              borderRadius: BorderRadius.circular(19),
                              border: Border.all(color: on ? AppColors.dark : AppColors.border, width: 1.5),
                            ),
                            child: Text(s, style: TextStyle(fontSize: 13, fontWeight: on ? FontWeight.w900 : FontWeight.w700, color: on ? Colors.white : AppColors.mid)),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  ...list.map((l) => _ListingTile(listing: l, meta: _meta, onTap: () => _openListing(l))),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: AppColors.border, width: 1.5)),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: widget.onRequest,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _meta.color,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: Text('내 조건으로 ${_meta.name} 제안 받기',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// 시세 막대 — 최저~최고 범위 위에 평균 위치를 표시
class _PriceBand extends StatelessWidget {
  final PriceStats stats;
  final CatMeta meta;
  const _PriceBand({required this.stats, required this.meta});

  @override
  Widget build(BuildContext context) {
    final span = stats.max - stats.min;
    final ratio = span <= 0 ? 0.5 : (stats.avg - stats.min) / span;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(color: meta.tint, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${meta.name} 평균 시세', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: meta.color)),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(won(stats.avg), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -1)),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Text(stats.unitLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.mid)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth;
              final x = (w * ratio).clamp(6.0, w - 6.0).toDouble();
              return SizedBox(
                height: 14,
                width: w,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0, right: 0, top: 5,
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(color: meta.color.a30, borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                    Positioned(
                      left: x - 7, top: 0,
                      child: Container(
                        width: 14, height: 14,
                        decoration: BoxDecoration(
                          color: meta.color,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.5),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('최저 ${wonShort(stats.min)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
              Text('최고 ${wonShort(stats.max)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
            ],
          ),
        ],
      ),
    );
  }
}

class _ListingTile extends StatelessWidget {
  final Listing listing;
  final CatMeta meta;
  final VoidCallback onTap;
  const _ListingTile({required this.listing, required this.meta, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l = listing;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border, width: 1.5),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.star_rounded, size: 14, color: AppColors.yellow),
                      const SizedBox(width: 2),
                      Text(l.reviews == 0 ? '리뷰 없음' : '${l.rating} (${l.reviews})', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(l.km > 0 ? '${l.area} · ${l.km.round()}km' : l.area, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.mid)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: l.chips.take(3).map((c) => _MiniChip(c, meta)).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(wonShort(l.price), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: meta.color, letterSpacing: -0.5)),
                const SizedBox(height: 2),
                Text(l.unitLabel, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w400, color: AppColors.light)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  final String label;
  final CatMeta meta;
  const _MiniChip(this.label, this.meta);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: meta.tint, borderRadius: BorderRadius.circular(8)),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: meta.color)),
    );
  }
}
