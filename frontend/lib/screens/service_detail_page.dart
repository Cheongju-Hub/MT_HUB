import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../core/korean_text.dart';
import '../widgets/common.dart';
import '../models/payment.dart';
import '../widgets/photo_widgets.dart';
import 'checkout_page.dart';
import 'option_detail_page.dart';

class ServiceDetailPage extends StatefulWidget {
  final ServiceItem item;
  final VoidCallback onBack;
  final VoidCallback onRequestQuote;
  final void Function(String hostName, {String? postId})? onNavigateToChat; // ✅ 채팅 탭 + 호스트명
  final bool isOwnerView; // ✅ 호스트가 서비스관리에서 내 서비스를 볼 때 — 찜/예약 버튼 숨김
  /// 누른 카드 사진과 이어지는 전환 이름 — 같은 서비스가 한 화면 여러 곳(홈의 두 목록 등)에 있어 화면마다 다르게 준다
  final String? heroTag;

  const ServiceDetailPage({
    super.key,
    required this.item,
    required this.onBack,
    required this.onRequestQuote,
    this.onNavigateToChat,
    this.isOwnerView = false,
    this.heroTag,
  });

  @override
  State<ServiceDetailPage> createState() => _ServiceDetailPageState();
}

class _ServiceDetailPageState extends State<ServiceDetailPage> {
  /// 내 서비스면 어디서 열든 사장님 보기(찜·예약 버튼 없음) — 서버가 자기 서비스 예약을 막지 않아서 화면에서 막는다
  bool get _ownerView {
    final me = UserSession.instance.userId;
    return widget.isOwnerView || (me != null && widget.item.hostId == me);
  }

  bool _isBooked = false; // ✅ 예약 완료 상태
  late VoidCallback _wishListener;
  String _reviewSort = '최신순'; // ✅ 리뷰 정렬 방식
  static const _reviewSorts = ['최신순', '별점 높은순', '별점 낮은순'];

  /// 서비스 이름·지역을 클립보드로 복사 (앱 내 링크가 없어서 글자로 공유한다)
  Future<void> _shareService() async {
    final item = widget.item;
    await Clipboard.setData(ClipboardData(text: 'SPACE HUB · ${item.title}${item.location.isEmpty ? '' : ' (${item.location})'} ${item.price}'));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('서비스 정보를 복사했어요'),
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.primary,
      duration: Duration(seconds: 2),
    ));
  }

  bool get _hasSimilar => kServices.any((s) => s.category == widget.item.category && s.id != widget.item.id);

  // ✅ 백엔드 ReviewSort와 같은 규칙 — 같은 별점이면 최신순. date는 'yyyy.MM.dd'라 문자열 비교로 날짜순 정렬 가능
  List<ReviewItem> get _sortedReviews {
    int newer(ReviewItem a, ReviewItem b) {
      final byDate = b.date.compareTo(a.date);
      if (byDate != 0) return byDate;
      return (int.tryParse(b.id) ?? 0).compareTo(int.tryParse(a.id) ?? 0);
    }
    final list = List<ReviewItem>.from(widget.item.reviews);
    switch (_reviewSort) {
      case '별점 높은순':
        list.sort((a, b) { final c = b.rating.compareTo(a.rating); return c != 0 ? c : newer(a, b); });
      case '별점 낮은순':
        list.sort((a, b) { final c = a.rating.compareTo(b.rating); return c != 0 ? c : newer(a, b); });
      default:
        list.sort(newer);
    }
    return list;
  }

  @override
  void initState() {
    super.initState();
    _wishListener = () { if (mounted) setState(() {}); };
    wishedServiceIds.addListener(_wishListener);
  }

  @override
  void dispose() {
    wishedServiceIds.removeListener(_wishListener);
    super.dispose();
  }

  bool get _isWished => wishedServiceIds.value.contains(widget.item.id);

  List<String> get _photos {
    final item = widget.item;
    if (item.images.isNotEmpty) return item.images.map((i) => i.url).toList();
    return item.imageUrl != null ? [item.imageUrl!] : const [];
  }

  /// 옵션 상세로 이동 — "이 옵션으로 예약하기"를 누르고 돌아오면 그 옵션으로 예약 시트를 연다
  Future<void> _openOption(ServiceOptionData option) async {
    final chosen = await Navigator.of(context).push<ServiceOptionData>(SlideRoute(
      page: OptionDetailPage(service: widget.item, option: option, isOwnerView: _ownerView),
    ));
    if (chosen != null && mounted) _showBookingSheet(preselected: chosen);
  }

  static const _maxBookingDays = 8;

  /// 예약 일정 고르기 — 이미 예약된 날은 달력에서 고를 수 없게 한다.
  /// 예약 현황을 못 불러와도 일정은 고를 수 있게 둔다 (달력에서만 못 막을 뿐)
  /// [onError]: 고를 수 없는 기간일 때의 안내 — 예약 시트 안에 보여 준다 (스낵바는 시트 뒤에 가려졌다)
  Future<DateTimeRange?> _pickDates(BuildContext ctx, ServiceOptionData option, void Function(String) onError) async {
    OptionDetail? detail;
    try {
      detail = await ApiService.fetchOptionDetail(widget.item.id, option.id);
    } catch (_) {}
    if (!ctx.mounted) return null;
    final now = DateTime.now();
    final booked = detail;
    final range = await showDateRangePicker(
      context: ctx,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      helpText: '이용 날짜 선택 (최대 $_maxBookingDays일)',
      selectableDayPredicate: booked == null ? null : (day, _, _) => !booked.isBooked(day),
    );
    // 금액은 옵션 1회분이라(Q24) 긴 기간을 고르면 그 기간 전체가 1회 가격에 묶인다 — 단체 모임 기준 최대 7박으로
    if (range != null && range.end.difference(range.start).inDays + 1 > _maxBookingDays) {
      if (ctx.mounted) onError('한 번에 최대 $_maxBookingDays일(${_maxBookingDays - 1}박)까지 예약할 수 있어요');
      return null;
    }
    if (range == null || booked == null || !ctx.mounted) return range;
    // 시작·끝은 비어 있어도 사이에 예약된 날이 끼면 안 된다
    for (var d = range.start; !d.isAfter(range.end); d = d.add(const Duration(days: 1))) {
      if (booked.isBooked(d)) {
        onError('선택한 기간에 이미 예약된 날이 있어요. 다른 날짜를 골라주세요');
        return null;
      }
    }
    return range;
  }

  void _showBookingSheet({ServiceOptionData? preselected}) {
    final item = widget.item;
    if (item.options.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('예약 가능한 옵션이 아직 등록되지 않았어요'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: Duration(seconds: 2),
      ));
      return;
    }
    ServiceOptionData selectedOption = preselected ?? item.options.first;
    DateTime? startDate;
    DateTime? endDate;
    int headcount = 10.clamp(1, selectedOption.capacity);
    bool isSubmitting = false;
    // 시트 안에 보이는 안내 — 스낵바는 시트 뒤에 떠서 안 보였다 (날짜 없이 누르면 아무 반응이 없는 것처럼 보임, 11/8 에뮬레이터)
    String? sheetError;
    bool dateMissing = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Container(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(sheetCtx).viewInsets.bottom + 28),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 20),
            Row(
              children: [
                Container(
                  width: 44, height: 44,
                  decoration: BoxDecoration(
                    color: item.tagColor.withAlpha(31),
                    borderRadius: BorderRadius.circular(12),
                    image: item.imageUrl != null ? DecorationImage(image: appImageProvider(item.imageUrl!), fit: BoxFit.cover) : null,
                  ),
                  child: item.imageUrl == null ? Icon(item.icon, color: item.tagColor, size: 20) : null,
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(item.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark), maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text('${item.hostName} · ${item.hostBadge}', style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
                ])),
              ],
            ),
            const SizedBox(height: 18),
            const Text('옵션 선택', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
            const SizedBox(height: 8),
            ...item.options.map((o) => GestureDetector(
              onTap: () => setSheetState(() {
                if (selectedOption.id != o.id) {
                  // 옵션마다 예약 현황이 달라서 고른 일정을 다시 받는다
                  startDate = null;
                  endDate = null;
                }
                selectedOption = o;
                if (headcount > o.capacity) headcount = o.capacity; // ✅ 옵션 변경 시 정원 초과 방지
              }),
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: selectedOption.id == o.id ? AppColors.primary3 : AppColors.bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: selectedOption.id == o.id ? AppColors.primary : AppColors.border, width: 1.5),
                ),
                child: Row(children: [
                  Icon(selectedOption.id == o.id ? Icons.radio_button_checked : Icons.radio_button_off, size: 18, color: selectedOption.id == o.id ? AppColors.primary : AppColors.light),
                  const SizedBox(width: 10),
                  if (o.imageUrl != null) ...[
                    Container(
                      width: 36, height: 36,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        image: DecorationImage(image: appImageProvider(o.imageUrl!), fit: BoxFit.cover),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(o.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark)),
                        Text('최대 ${o.capacity}명', style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                  Text('₩${o.price.toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.primary)),
                ]),
              ),
            )),
            const SizedBox(height: 10),
            const Text('예약 일정', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: () async {
                final range = await _pickDates(sheetCtx, selectedOption, (m) => setSheetState(() { sheetError = m; dateMissing = true; }));
                if (range != null) {
                  setSheetState(() { startDate = range.start; endDate = range.end; dateMissing = false; sheetError = null; });
                }
              },
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: dateMissing ? AppColors.orange : AppColors.border, width: 1.5)),
                child: Row(children: [
                  Icon(Icons.date_range_rounded, size: 18, color: dateMissing ? AppColors.orange : AppColors.mid),
                  const SizedBox(width: 10),
                  Text(
                    (startDate != null && endDate != null)
                        ? '${startDate!.year}.${startDate!.month.toString().padLeft(2, '0')}.${startDate!.day.toString().padLeft(2, '0')} — ${endDate!.year}.${endDate!.month.toString().padLeft(2, '0')}.${endDate!.day.toString().padLeft(2, '0')}'
                        : '날짜를 선택해주세요',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('인원 수', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
                Text('최대 ${selectedOption.capacity}명', style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 8),
            Row(children: [
              GestureDetector(
                onTap: () => setSheetState(() => headcount = (headcount - 1).clamp(1, selectedOption.capacity)),
                child: Container(width: 36, height: 36, decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.border, width: 1.5)), child: const Icon(Icons.remove, size: 16)),
              ),
              SizedBox(width: 60, child: Text('$headcount명', textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.primary))),
              GestureDetector(
                onTap: () => setSheetState(() => headcount = (headcount + 1).clamp(1, selectedOption.capacity)),
                child: Container(width: 36, height: 36, decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.primary, width: 1.5)), child: const Icon(Icons.add, size: 16, color: AppColors.primary)),
              ),
            ]),
            if (sheetError != null) ...[
              const SizedBox(height: 14),
              Row(children: [
                const Icon(Icons.error_outline_rounded, size: 16, color: AppColors.orange),
                const SizedBox(width: 6),
                Expanded(child: Text(sheetError!, style: const TextStyle(fontSize: 12, color: AppColors.orange, fontWeight: FontWeight.w700))),
              ]),
            ],
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: OutlinedButton(
                onPressed: () => Navigator.pop(sheetCtx),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), side: const BorderSide(color: AppColors.border), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                child: const Text('취소', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700)),
              )),
              const SizedBox(width: 10),
              Expanded(child: ElevatedButton(
                onPressed: isSubmitting ? null : () async {
                  if (startDate == null || endDate == null) {
                    setSheetState(() { dateMissing = true; sheetError = '예약 일정을 먼저 선택해주세요'; });
                    return;
                  }
                  setSheetState(() { isSubmitting = true; sheetError = null; });
                  final String reservationId;
                  try {
                    reservationId = await ApiService.createReservation(
                      optionId: selectedOption.id,
                      startDate: startDate!,
                      endDate: endDate!,
                      headcount: headcount,
                    );
                  } catch (e) {
                    setSheetState(() { isSubmitting = false; sheetError = ApiService.errorMessage(e, fallback: '예약에 실패했어요. 다시 시도해주세요'); });
                    return;
                  }
                  // 예약이 만들어지면 시트를 닫고 결제 화면으로
                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                  if (!mounted) return;
                  String d(DateTime v) => '${v.year}.${v.month.toString().padLeft(2, '0')}.${v.day.toString().padLeft(2, '0')}';
                  final receipt = await openCheckout(context, CheckoutOrder(
                    reservationId: reservationId,
                    title: item.title,
                    optionName: selectedOption.name,
                    hostName: item.hostName,
                    schedule: startDate == endDate ? d(startDate!) : '${d(startDate!)} — ${d(endDate!)}',
                    headcount: headcount,
                    amount: selectedOption.price,
                  ));
                  if (!mounted) return;
                  if (receipt == null) {
                    // 결제를 안 하고 나와도 예약은 남아 있으니 이어서 결제할 곳을 알려준다
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('예약은 저장됐어요. 마이 > 예약 내역에서 이어서 결제할 수 있어요'),
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: AppColors.dark,
                      duration: Duration(seconds: 3),
                    ));
                    return;
                  }
                  setState(() => _isBooked = true);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Row(children: [
                      const Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
                      const SizedBox(width: 8),
                      Expanded(child: Text('결제 완료! ${item.hostName}에게 예약을 요청했어요 🎉', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                    ]),
                    behavior: SnackBarBehavior.floating,
                    backgroundColor: AppColors.successGreen,
                    duration: const Duration(seconds: 3),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ));
                },
                style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: AppColors.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 0),
                child: isSubmitting
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                    : const FittedBox(fit: BoxFit.scaleDown, child: Text('예약하고 결제하기', maxLines: 1, style: TextStyle(fontWeight: FontWeight.w900, color: Colors.white))), // 반 폭 버튼 — 큰 글씨에서 두 줄로 꺾여 잘리지 않게
              )),
            ]),
          ],
        ),
        ),
        ),
      ),
    );
  }

  void _toggleWish() {
    final next = Set<String>.from(wishedServiceIds.value);
    if (_isWished) {
      next.remove(widget.item.id);
      ApiService.removeWish(widget.item.id); // 🔄 DELETE /wishes/:id
    } else {
      next.add(widget.item.id);
      ApiService.addWish(widget.item.id); // 🔄 POST /wishes
    }
    wishedServiceIds.value = next;
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) { if (!didPop && Visibility.of(context)) widget.onBack(); }, // 다른 탭에 가려져 있으면 닫지 않는다
      child: Scaffold(
      backgroundColor: AppColors.bg,
      body: StatusBarScrim(showAfter: 200, title: widget.item.title, onBack: widget.onBack, child: Stack( // 히어로(240)가 지나가면 상태 표시줄 뒤에 배경 + 뒤로가기 상단바
        children: [
          // ── 스크롤 본문 ──────────────────────────
          CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // 히어로 헤더
              SliverToBoxAdapter(
                child: Hero(
                  tag: widget.heroTag ?? 'service_thumb_${item.id}',
                  // 날아가는 동안은 사진 한 장만 — 사진 넘기기·아이콘까지 함께 커지면 어색하다
                  flightShuttleBuilder: (_, anim, _, _, _) => item.imageUrl == null
                      ? Container(color: item.tagColor)
                      : AppImage(item.imageUrl!),
                  child: Container(
                  height: 240,
                  decoration: BoxDecoration(
                    gradient: item.imageUrl == null
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [item.tagColor.withAlpha(217), item.tagColor],
                        )
                      : null,
                  ),
                  child: Stack(
                    children: [
                      if (_photos.isNotEmpty) Positioned.fill(child: PhotoCarousel(urls: _photos)),
                      // 사진이 있으면 상단 아이콘/텍스트 대비를 위한 어두운 그라데이션
                      // (터치는 통과시켜야 아래 사진을 넘길 수 있다)
                      if (item.imageUrl != null)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Colors.black.withAlpha(90), Colors.transparent, Colors.black.withAlpha(70)],
                                  stops: const [0.0, 0.5, 1.0],
                                ),
                              ),
                            ),
                          ),
                        ),
                      // 배경 물방울
                      if (item.imageUrl == null) ...[
                      Positioned(top: -40, right: -40, child: Container(width: 180, height: 180, decoration: BoxDecoration(color: Colors.white.withAlpha(20), shape: BoxShape.circle))),
                      Positioned(bottom: -20, left: -20, child: Container(width: 120, height: 120, decoration: BoxDecoration(color: Colors.white.withAlpha(15), shape: BoxShape.circle))),
                      ],
                      // 상단 앱바
                      SafeArea(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                tooltip: '뒤로',
                                icon: Container(
                                  width: 36, height: 36,
                                  decoration: BoxDecoration(color: Colors.white.withAlpha(51), borderRadius: BorderRadius.circular(12)),
                                  child: const Icon(Icons.chevron_left, color: Colors.white, size: 22),
                                ),
                                onPressed: widget.onBack,
                              ),
                              Row(
                                children: [
                                  // 내 서비스를 볼 때는 찜하지 않는다 (아래 찜·예약 버튼도 숨김)
                                  if (!_ownerView) IconButton(
                                    tooltip: _isWished ? '찜 해제' : '찜하기',
                                    icon: Container(
                                      width: 36, height: 36,
                                      decoration: BoxDecoration(color: Colors.white.withAlpha(51), borderRadius: BorderRadius.circular(12)),
                                      child: Icon(_isWished ? Icons.favorite : Icons.favorite_border, color: Colors.white, size: 18),
                                    ),
                                    onPressed: () => _toggleWish(),
                                  ),
                                  IconButton(
                                    tooltip: '공유',
                                    icon: Container(
                                      width: 36, height: 36,
                                      decoration: BoxDecoration(color: Colors.white.withAlpha(51), borderRadius: BorderRadius.circular(12)),
                                      child: const Icon(Icons.share_outlined, color: Colors.white, size: 18),
                                    ),
                                    onPressed: _shareService,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      // 중앙 아이콘 (사진이 없을 때만) / 사진이 있으면 카테고리 배지만 하단에 표시
                      if (item.imageUrl == null)
                        Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const SizedBox(height: 36),
                              Icon(item.icon, size: 64, color: Colors.white.withAlpha(230)),
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                decoration: BoxDecoration(color: Colors.white.withAlpha(51), borderRadius: BorderRadius.circular(20)),
                                child: Text(item.category, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                              ),
                            ],
                          ),
                        )
                      else
                        Positioned(
                          left: 18, bottom: 16,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(color: Colors.white.withAlpha(51), borderRadius: BorderRadius.circular(20)),
                            child: Text(item.category, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                          ),
                        ),
                    ],
                  ),
                  ), // Container
                ), // Hero
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── 타이틀 + 태그 ──────────────
                      Row(
                        children: [
                          if (item.tag.isNotEmpty) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: item.tagColor, borderRadius: BorderRadius.circular(8)),
                              child: Text(item.tag, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.border)),
                            child: Text(item.category, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.mid)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(item.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(Icons.location_on_rounded, size: 14, color: AppColors.light),
                          const SizedBox(width: 3),
                          Text(item.location, style: const TextStyle(fontSize: 13, color: AppColors.mid, fontWeight: FontWeight.w600)),
                          const SizedBox(width: 12),
                          if (item.reviews.isEmpty)
                            const Text('아직 리뷰가 없어요', style: TextStyle(fontSize: 12, color: AppColors.light))
                          else ...[
                            const Icon(Icons.star_rounded, size: 14, color: AppColors.yellow),
                            const SizedBox(width: 3),
                            Text(item.score, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
                            Text(' (${item.reviewCount}개 리뷰)', style: const TextStyle(fontSize: 12, color: AppColors.light)),
                          ],
                        ],
                      ),

                      const SizedBox(height: 18),

                      // ── 호스트 정보 ────────────────
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border, width: 1.5),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 48, height: 48,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(colors: [item.tagColor, item.tagColor.withAlpha(153)]),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Center(child: Text(item.hostName[0], style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900))),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(item.hostName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark)),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(6)),
                                        child: Text(item.hostBadge, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: AppColors.primary)),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 18),

                      // ── 서비스 설명 ────────────────
                      const Text('서비스 소개', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
                      const SizedBox(height: 10),
                      Text(item.description, style: const TextStyle(fontSize: 13, color: AppColors.mid, height: 1.7, fontWeight: FontWeight.w500)),

                      const SizedBox(height: 18),

                      // ── 옵션(세부 서비스) — 눌러서 사진·인원·편의시설을 예약 전에 확인 ──────────────
                      if (item.options.isNotEmpty) ...[
                        const Text('옵션', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
                        const SizedBox(height: 12),
                        ...item.options.map(_buildOptionCard),
                        const SizedBox(height: 10),
                      ],

                      // ── 주요 시설/특징 ──────────────
                      if (item.highlights.isNotEmpty) ...[
                      const Text('주요 시설 및 특징', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
                      const SizedBox(height: 12),
                      // 글자 길이만큼의 칩을 줄바꿈해 늘어놓는다. (전에는 GridView라 상태 표시줄 높이만큼 위 여백이 생기고 칩이 반 폭으로 늘어났다)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: item.highlights.map((h) {
                          IconData ico;
if (h.contains('주차')) {
    ico = Icons.local_parking_rounded;
  } else if (h.contains('바비큐') || h.contains('바베큐') || h.contains('취사')) {
    ico = Icons.outdoor_grill_rounded;
  } else if (h.contains('수영') || h.contains('풀')) {
    ico = Icons.pool_rounded;
  } else if (h.contains('와이파이') || h.contains('WiFi')) {
    ico = Icons.wifi_rounded;
  } else if (h.contains('버스') || h.contains('픽업')) {
    ico = Icons.directions_bus_rounded;
  } else if (h.contains('명') || h.contains('인원')) {
    ico = Icons.group_rounded;
  } else if (h.contains('단독') || h.contains('전용')) {
    ico = Icons.lock_rounded;
  } else {
    ico = Icons.check_circle_rounded;
  }
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(color: item.tagColor.withAlpha(26), borderRadius: BorderRadius.circular(20)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(ico, size: 14, color: item.tagColor),
                                const SizedBox(width: 6),
                                Flexible(child: Text(h, style: TextStyle(fontSize: 12.5, color: item.tagColor, fontWeight: FontWeight.w700))),
                              ],
                            ),
                          );
                        }).toList(),
                      ),

                      ],
                      const SizedBox(height: 18),

                      // ── 가격 안내 ──────────────────
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border, width: 1.5),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('가격 안내', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                const Text('기본 요금', style: TextStyle(fontSize: 13, color: AppColors.mid, fontWeight: FontWeight.w600)),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(item.price, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.primary)),
                                    // 백엔드 옵션 상세의 priceUnit과 같은 기준
                                    Text(
                                      item.category == '펜션' ? '1박 기준' :
                                      item.category == '전세버스' ? '1대 기준' :
                                      item.category == '식당' ? '1인 기준' :
                                      item.category == '워크숍' || item.category == '파티룸' ? '1일 기준' : '기본 패키지',
                                      style: const TextStyle(fontSize: 10, color: AppColors.light, fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(color: AppColors.blue3, borderRadius: BorderRadius.circular(10)),
                              child: const Row(
                                children: [
                                  Icon(Icons.info_outline_rounded, size: 13, color: AppColors.blue),
                                  SizedBox(width: 6),
                                  Expanded(child: Text('조건을 올려 사장님 제안을 받으면 금액을 조율할 수 있어요', style: TextStyle(fontSize: 11, color: AppColors.blue, fontWeight: FontWeight.w600))),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 18),

                      // ── 리뷰 섹션 ──────────────────
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Text('리뷰', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(10)),
                                child: Text('${item.reviews.length}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: AppColors.primary)),
                              ),
                            ],
                          ),
                          if (item.reviews.isNotEmpty)
                            Row(
                              children: [
                                const Icon(Icons.star_rounded, size: 14, color: AppColors.yellow),
                                const SizedBox(width: 3),
                                Text(item.score, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.dark)),
                              ],
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      // ✅ 리뷰가 없을 때 빈 칸 대신 안내
                      if (item.reviews.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 22),
                          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border, width: 1.5)),
                          child: const Column(
                            children: [
                              Icon(Icons.rate_review_outlined, size: 26, color: AppColors.light),
                              SizedBox(height: 8),
                              Text('아직 리뷰가 없어요', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.mid)),
                              SizedBox(height: 2),
                              Text('이용 후 첫 리뷰를 남겨주세요', style: TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      // ✅ 별점 평균 + 분포 바
                      if (item.reviews.isNotEmpty) Builder(builder: (ctx) {
                        final avg = item.reviews.map((r) => r.rating).reduce((a, b) => a + b) / item.reviews.length;
                        return Container(
                          padding: const EdgeInsets.all(14),
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border, width: 1.5)),
                          child: Row(
                            children: [
                              // 평균 점수
                              Column(
                                children: [
                                  Text(avg.toStringAsFixed(1), style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: AppColors.dark, height: 1)),
                                  const SizedBox(height: 4),
                                  Row(children: List.generate(5, (i) => Icon(i < avg.floor() ? Icons.star_rounded : (i < avg ? Icons.star_half_rounded : Icons.star_border_rounded), size: 14, color: AppColors.yellow))),
                                  const SizedBox(height: 2),
                                  Text('${item.reviews.length}개', style: const TextStyle(fontSize: 10, color: AppColors.light, fontWeight: FontWeight.w600)),
                                ],
                              ),
                              const SizedBox(width: 16),
                              // 별점 분포 바
                              Expanded(
                                child: Column(
                                  children: List.generate(5, (i) {
                                    final star = 5 - i;
                                    final cnt = item.reviews.where((r) => r.rating.round() == star).length;
                                    final ratio = item.reviews.isEmpty ? 0.0 : cnt / item.reviews.length;
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 2),
                                      child: Row(
                                        children: [
                                          Text('$star', style: const TextStyle(fontSize: 10, color: AppColors.mid, fontWeight: FontWeight.w700)),
                                          const SizedBox(width: 4),
                                          const Icon(Icons.star_rounded, size: 10, color: AppColors.yellow),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: ClipRRect(
                                              borderRadius: BorderRadius.circular(4),
                                              child: LinearProgressIndicator(
                                                value: ratio,
                                                backgroundColor: AppColors.border,
                                                color: AppColors.yellow,
                                                minHeight: 6,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          SizedBox(width: 16, child: Text('$cnt', style: const TextStyle(fontSize: 10, color: AppColors.light, fontWeight: FontWeight.w600))),
                                        ],
                                      ),
                                    );
                                  }),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                      // ✅ 리뷰 정렬 탭
                      if (item.reviews.length > 1)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: _reviewSorts.map((s) {
                              final selected = _reviewSort == s;
                              return GestureDetector(
                                onTap: () => setState(() => _reviewSort = s),
                                child: Container(
                                  margin: const EdgeInsets.only(right: 6),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: selected ? AppColors.primary3 : AppColors.surface,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: selected ? AppColors.primary : AppColors.border, width: 1.2),
                                  ),
                                  child: Text(s, style: TextStyle(fontSize: 11, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: selected ? AppColors.primary : AppColors.mid)),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ..._sortedReviews.map((r) => _buildReviewCard(r, item.tagColor)),

                      // ── 유사 서비스 추천 (없으면 섹션째 숨김) ──────────────
                      if (_hasSimilar) ...[
                      const SizedBox(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('비슷한 서비스', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(8)),
                            child: Text(item.category, style: const TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ...() {
                        final similar = kServices
                            .where((s) => s.category == item.category && s.id != item.id)
                            .take(3)
                            .toList();
                        return similar.map((s) => GestureDetector(
                          onTap: () {
                            // ✅ 유사 서비스 → 현재 상세 교체 (State에서 _selectedDetail 교체)
                            // ServiceDetailPage는 StatefulWidget이라 직접 내부 State 교체 불가
                            // → onBack 후 SearchPage에서 새 상세 진입
                            widget.onBack();
                            // onBack은 _selectedDetail = null로 돌아감
                            // SearchPage에서는 직접 탭을 구현해야 하므로 현재 구조상
                            // SearchPage._selectedDetail에 접근 불가 → Navigator push로 해결
                            Navigator.of(context).push(SlideRoute(page: ServiceDetailPage(
                              item: s,
                              onBack: () => Navigator.pop(context),
                              onRequestQuote: widget.onRequestQuote,
                              onNavigateToChat: widget.onNavigateToChat,
                            )));
                          },
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.bg,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.border, width: 1.5),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 52, height: 52,
                                  decoration: BoxDecoration(
                                    color: s.cardColor,
                                    borderRadius: BorderRadius.circular(12),
                                    image: s.imageUrl != null
                                      ? DecorationImage(image: appImageProvider(s.imageUrl!), fit: BoxFit.cover)
                                      : null,
                                  ),
                                  child: s.imageUrl == null ? Center(child: Icon(s.icon, color: s.tagColor, size: 24)) : null,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // 오른쪽 가격 때문에 폭이 좁다 — "대청호 호수뷰 단…"으로 잘리지 않게 두 줄까지 단어 단위로
                                      Text(keepWords(s.title), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
                                      const SizedBox(height: 3),
                                      Text(s.location, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(s.price, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.primary)),
                                    // 리뷰 없는 서비스는 "★ 0.0" 대신 "신규" (다른 목록과 같게)
                                    if ((int.tryParse(s.reviewCount) ?? 0) == 0)
                                      const Text('신규', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.primary))
                                    else
                                      Row(children: [
                                        const Icon(Icons.star_rounded, size: 11, color: AppColors.yellow),
                                        const SizedBox(width: 2),
                                        Text(s.score, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                                      ]),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ));
                      }(),
                      ],

                      const SizedBox(height: 100), // 하단 버튼 공간
                    ],
                  ),
                ),
              ),
            ],
          ),

          // ── 하단 고정 버튼 ────────────────────────
          if (!_ownerView) Positioned(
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
                  // 찜 버튼
                  GestureDetector(
                    onTap: () => _toggleWish(),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 52, height: 52,
                      decoration: BoxDecoration(
                        color: _isWished ? AppColors.pink.withAlpha(31) : AppColors.bg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _isWished ? AppColors.pink : AppColors.border, width: 1.5),
                      ),
                      child: Icon(_isWished ? Icons.favorite : Icons.favorite_border, color: _isWished ? AppColors.pink : AppColors.light, size: 22, semanticLabel: _isWished ? '찜 해제' : '찜하기'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  // ✅ 즉시예약은 협상/채팅이 필요 없어 예약 버튼만 노출
                  // (채팅은 견적 제출 시에만 자동 생성되므로 즉시예약 서비스엔 채팅방이 없음)
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _isBooked ? null : () => _showBookingSheet(),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        backgroundColor: _isBooked ? AppColors.successGreen : AppColors.primary,
                        disabledBackgroundColor: AppColors.successGreen,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        elevation: 0,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(_isBooked ? Icons.check_circle_rounded : Icons.calendar_today_rounded, size: 16, color: Colors.white),
                          const SizedBox(width: 5),
                          Text(_isBooked ? '예약 완료' : '예약하기', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
                        ],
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

  Widget _buildOptionCard(ServiceOptionData o) {
    final unit = priceUnitOf(widget.item.category);
    return GestureDetector(
      onTap: () => _openOption(o),
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border, width: 1.5)),
        child: Row(
          children: [
            Container(
              width: 64, height: 64,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: widget.item.cardColor, borderRadius: BorderRadius.circular(10)),
              child: o.imageUrl != null ? AppImage(o.imageUrl!) : Icon(widget.item.icon, size: 26, color: widget.item.tagColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(o.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
                  const SizedBox(height: 2),
                  Text(
                    [if (o.baseCapacity != null) '기준 ${o.baseCapacity}명', '최대 ${o.capacity}명', ...o.amenities.take(2)].join(' · '),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text('₩${formatWon(o.price)}${unit.isEmpty ? '' : ' / $unit'}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.primary)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.light),
          ],
        ),
      ),
    );
  }

  Widget _buildReviewCard(ReviewItem review, Color accentColor) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 32, height: 32,
                    decoration: BoxDecoration(color: accentColor.withAlpha(31), borderRadius: BorderRadius.circular(10)),
                    child: Center(child: Text(review.name[0], style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: accentColor))),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(review.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
                      Text(review.date, style: const TextStyle(fontSize: 10, color: AppColors.light, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ],
              ),
              Row(
                children: List.generate(5, (i) => Icon(
                  i < review.rating.floor() ? Icons.star_rounded : (i < review.rating ? Icons.star_half_rounded : Icons.star_border_rounded),
                  size: 13, color:  AppColors.yellow,
                )),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(review.comment, style: const TextStyle(fontSize: 12, color: AppColors.mid, height: 1.6, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}

