import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';
import '../widgets/photo_widgets.dart';

// ════════════════════════════════════════════════
// 옵션(세부 서비스) 상세 — 예약하기 전에 방·버스 등 옵션별 사진, 인원, 편의시설,
// 이미 예약된 날짜를 확인한다. "이 옵션으로 예약하기"를 누르면 그 옵션을 돌려주며 닫는다.
// ════════════════════════════════════════════════
class OptionDetailPage extends StatefulWidget {
  final ServiceItem service;
  final ServiceOptionData option;
  final bool isOwnerView; // 호스트가 내 서비스를 볼 때 — 예약 버튼 숨김
  const OptionDetailPage({super.key, required this.service, required this.option, this.isOwnerView = false});

  @override
  State<OptionDetailPage> createState() => _OptionDetailPageState();
}

class _OptionDetailPageState extends State<OptionDetailPage> {
  late ServiceOptionData _option = widget.option; // 목록의 값으로 먼저 그리고, 받아오면 최신으로 바꾼다
  OptionDetail? _detail;
  bool _loadFailed = false;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final optionId = _option.id;
    setState(() { _detail = null; _loadFailed = false; });
    try {
      final detail = await ApiService.fetchOptionDetail(widget.service.id, optionId);
      if (!mounted || optionId != _option.id) return; // 그사이 다른 옵션으로 바꿨으면 버린다
      setState(() { _detail = detail; _option = detail.option; });
    } catch (_) {
      if (mounted && optionId == _option.id) setState(() => _loadFailed = true);
    }
  }

  void _switchTo(ServiceOptionData other) {
    // 다른 옵션 응답에는 요약만 있어서, 서비스가 들고 있는 전체 정보를 먼저 쓴다
    final full = widget.service.options.where((o) => o.id == other.id).firstOrNull ?? other;
    setState(() => _option = full);
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _load();
  }

  String get _unit => _detail?.priceUnit ?? priceUnitOf(widget.service.category);

  String _day(DateTime d) => '${d.month}/${d.day}';

  @override
  Widget build(BuildContext context) {
    final photos = _option.images.isNotEmpty
        ? _option.images.map((i) => i.url).toList()
        : (_option.imageUrl != null ? [_option.imageUrl!] : const <String>[]);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Column(
        children: [
          Expanded(
            child: CustomScrollView(
              controller: _scroll,
              physics: const BouncingScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: _buildPhotos(photos)),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.service.title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
                        const SizedBox(height: 4),
                        Text(_option.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('₩${formatWon(_option.price)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.primary)),
                            if (_unit.isNotEmpty) ...[
                              const SizedBox(width: 4),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: Text('/ $_unit', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 16),
                        _buildCapacity(),
                        if ((_option.description ?? '').isNotEmpty) ...[
                          const SizedBox(height: 20),
                          _sectionTitle('소개'),
                          Text(_option.description!, style: const TextStyle(fontSize: 13, color: AppColors.mid, height: 1.6, fontWeight: FontWeight.w500)),
                        ],
                        if (_option.amenities.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          _sectionTitle('편의시설'),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: _option.amenities.map((a) => Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.border, width: 1.2)),
                              child: Text(a, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.dark)),
                            )).toList(),
                          ),
                        ],
                        ..._buildBooked(),
                        ..._buildOthers(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!widget.isOwnerView) _buildBottomBar(),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
  );

  Widget _buildPhotos(List<String> photos) {
    final s = widget.service;
    return SizedBox(
      height: 260,
      child: Stack(
        children: [
          Positioned.fill(
            child: photos.isNotEmpty
                ? PhotoCarousel(key: ValueKey(_option.id), urls: photos)
                : Container(
                    decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [s.tagColor.withAlpha(217), s.tagColor])),
                    alignment: Alignment.center,
                    child: Icon(s.icon, size: 64, color: Colors.white.withAlpha(230)),
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: IconButton(
  tooltip: '뒤로',
                icon: Container(
                  width: 36, height: 36,
                  decoration: BoxDecoration(color: Colors.black.withAlpha(90), borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.chevron_left, color: Colors.white, size: 22),
                ),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCapacity() {
    final items = [
      if (_option.baseCapacity != null) ('기준 인원', '${_option.baseCapacity}명'),
      ('최대 인원', '${_option.capacity}명'),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border, width: 1.5)),
      child: Row(
        children: [
          for (final (label, value) in items)
            Expanded(
              child: Column(
                children: [
                  Text(label, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.dark)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildBooked() {
    final periods = _detail?.bookedPeriods ?? const <DateTimeRange>[];
    if (_loadFailed) {
      return [
        const SizedBox(height: 20),
        GestureDetector(
          onTap: _load,
          child: const Text('예약 현황을 불러오지 못했어요. 눌러서 다시 시도', style: TextStyle(fontSize: 12, color: AppColors.orange, fontWeight: FontWeight.w700)),
        ),
      ];
    }
    if (periods.isEmpty) return const [];
    const shown = 6;
    return [
      const SizedBox(height: 20),
      _sectionTitle('이미 예약된 날짜'),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          ...periods.take(shown).map((p) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: AppColors.orangeBg, borderRadius: BorderRadius.circular(8)),
            child: Text(
              p.start == p.end ? _day(p.start) : '${_day(p.start)} ~ ${_day(p.end)}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.orange),
            ),
          )),
          if (periods.length > shown)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Text('외 ${periods.length - shown}건', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
            ),
        ],
      ),
    ];
  }

  List<Widget> _buildOthers() {
    final others = _detail?.otherOptions ?? const <ServiceOptionData>[];
    if (others.isEmpty) return const [];
    return [
      const SizedBox(height: 20),
      _sectionTitle('다른 옵션'),
      ...others.map((o) => GestureDetector(
        onTap: () => _switchTo(o),
        behavior: HitTestBehavior.opaque,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border, width: 1.2)),
          child: Row(
            children: [
              Container(
                width: 44, height: 44,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(10)),
                child: o.imageUrl != null ? AppImage(o.imageUrl!) : const Icon(Icons.image_outlined, size: 20, color: AppColors.light),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(o.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
                    Text('최대 ${o.capacity}명', style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              Text('₩${formatWon(o.price)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.primary)),
              const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.light),
            ],
          ),
        ),
      )),
    ];
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
      decoration: const BoxDecoration(color: AppColors.surface, border: Border(top: BorderSide(color: AppColors.border))),
      child: ElevatedButton(
        onPressed: () => Navigator.of(context).pop(_option),
        style: ElevatedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          backgroundColor: AppColors.primary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          elevation: 0,
        ),
        child: const Text('이 옵션으로 예약하기', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white)),
      ),
    );
  }
}
