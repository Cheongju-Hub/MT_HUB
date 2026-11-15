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

  static const _webBase = String.fromEnvironment('WEB_BASE_URL', defaultValue: 'https://mthubtest.vercel.app');

  /// 단톡방에 붙여 넣을 소개 글 — 이름·지역·가격·평점·인원을 줄마다 (전에는 한 줄로 이어 붙인 글이라 읽기 어려웠다, 팀 테스트 11/11)
  String _shareText() {
    final item = widget.item;
    final unit = priceUnitOf(item.category);
    final prices = item.options.map((o) => o.price).where((p) => p > 0).toList()..sort();
    final most = item.options.isEmpty ? 0 : item.options.map((o) => o.capacity).reduce((a, b) => a > b ? a : b);
    return [
      '[SPACE HUB] ${item.title}',
      [
        if (item.location.isNotEmpty) item.location,
        if (prices.isNotEmpty) '${unit.isEmpty ? '' : '$unit '}₩${formatWon(prices.first)}부터' else '가격은 요청으로 제안 받기',
      ].join(' · '),
      if (_reviews.isNotEmpty) '★ $_score (리뷰 ${_reviews.length}개)',
      if (most > 0) '최대 $most명까지',
      '',
      'SPACE HUB에서 "${item.title}" 검색해 보세요',
      _webBase,
    ].join('\n');
  }

  /// 공유 — 보낼 글을 미리 보여 주고 복사한다 (앱 안 링크가 없어서 글로 공유한다)
  Future<void> _shareService() async {
    final text = _shareText();
    await showModalBottomSheet<void>(
      context: context,
      // 작은 폰·큰 글씨에서는 글이 기본 높이(화면의 9/16)를 넘어 "글 복사하기" 버튼이 잘렸다 (Q316) — 내용만큼 키우고, 그래도 넘치면 스크롤
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(sheetCtx).size.height * 0.9),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 18),
            const Text('친구에게 공유하기', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
            const SizedBox(height: 4),
            const Text('아래 글을 복사해 단톡방에 붙여 넣어 보세요', style: TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border, width: 1.5)),
              child: Text(text, style: const TextStyle(fontSize: 13, color: AppColors.dark, height: 1.6, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: text));
                if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('공유할 글을 복사했어요. 단톡방에 붙여 넣어 보세요'),
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: AppColors.primary,
                  duration: Duration(seconds: 2),
                ));
              },
              icon: const Icon(Icons.copy_rounded, size: 18, color: Colors.white),
              label: const Text('글 복사하기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                elevation: 0,
              ),
            ),
          ],
        )),
      ),
    );
  }

  bool get _hasSimilar => kServices.any((s) => s.category == widget.item.category && s.id != widget.item.id);

  // ✅ 백엔드 ReviewSort와 같은 규칙 — 같은 별점이면 최신순. date는 'yyyy.MM.dd'라 문자열 비교로 날짜순 정렬 가능
  List<ReviewItem> get _sortedReviews {
    int newer(ReviewItem a, ReviewItem b) {
      final byDate = b.date.compareTo(a.date);
      if (byDate != 0) return byDate;
      return (int.tryParse(b.id) ?? 0).compareTo(int.tryParse(a.id) ?? 0);
    }
    final list = List<ReviewItem>.from(_reviews);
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

  // 리뷰는 열 때마다 서버에서 다시 받는다 — 목록에 담아 둔 것은 홈을 처음 불러올 때의 것이라 방금 쓴 리뷰가 빠져 있었다
  List<ReviewItem>? _freshReviews;
  List<ReviewItem> get _reviews => _freshReviews ?? widget.item.reviews;
  String get _score => _reviews.isEmpty
      ? widget.item.score
      : (_reviews.map((r) => r.rating).reduce((a, b) => a + b) / _reviews.length).toStringAsFixed(1);

  Future<void> _refreshReviews() async {
    final list = await ApiService.fetchServiceReviews(widget.item.id);
    if (list != null && mounted) setState(() => _freshReviews = list);
  }

  @override
  void initState() {
    super.initState();
    _wishListener = () { if (mounted) setState(() {}); };
    wishedServiceIds.addListener(_wishListener);
    _refreshReviews();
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
    // 식당처럼 하루만 이용하는 곳은 날짜 하나만 고른다 (기간 달력이면 7박 8일도 골라졌다 — 팀 테스트 11/11)
    if (isSingleDayCategory(widget.item.category)) {
      final today = DateTime(now.year, now.month, now.day);
      var initial = today;
      while (booked != null && booked.isBooked(initial) && initial.isBefore(today.add(const Duration(days: 364)))) {
        initial = initial.add(const Duration(days: 1));
      }
      final day = await showDatePicker(
        context: ctx,
        firstDate: today,
        initialDate: initial,
        lastDate: today.add(const Duration(days: 365)),
        helpText: '이용 날짜 선택',
        selectableDayPredicate: booked == null ? null : (d) => !booked.isBooked(d),
      );
      return day == null ? null : DateTimeRange(start: day, end: day);
    }
    // 펜션은 퇴실일 밤을 쓰지 않으니, 시작일을 고른 뒤에는 다른 손님의 입실일도 퇴실일로 고를 수 있다
    // (전에는 막혀서 연달아 예약할 수 없었다 — 서버 DateAvailability는 허용)
    final lastDayFree = !occupiesLastDay(widget.item.category);
    final range = await showDateRangePicker(
      context: ctx,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      helpText: '이용 날짜 선택 (최대 $_maxBookingDays일)',
      selectableDayPredicate: booked == null
          ? null
          : (day, start, end) => !booked.isBooked(day) || (lastDayFree && start != null && end == null && day.isAfter(start)),
    );
    // 한 번에 너무 긴 기간은 받지 않는다 — 단체 모임 기준 최대 7박
    if (range != null && range.end.difference(range.start).inDays + 1 > _maxBookingDays) {
      if (ctx.mounted) onError('한 번에 최대 $_maxBookingDays일(${_maxBookingDays - 1}박)까지 예약할 수 있어요');
      return null;
    }
    if (range == null || booked == null || !ctx.mounted) return range;
    // 시작·끝은 비어 있어도 사이에 예약된 날이 끼면 안 된다 (펜션은 묵는 밤만 — 퇴실일은 빼고)
    if (booked.overlapsBooked(range.start, range.end, lastDayFree: lastDayFree)) {
      onError('선택한 기간에 이미 예약된 날이 있어요. 다른 날짜를 골라주세요');
      return null;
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
            Text(_optionHeading(item.category), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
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
                  // 상세의 옵션 카드와 같은 표기 — "₩680,000 / 1박" (총액은 아래 결제 예정 금액에)
                  Text('₩${formatWon(o.price)}${priceUnitOf(item.category).isEmpty ? '' : ' / ${priceUnitOf(item.category)}'}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.primary)),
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
                        ? (startDate == endDate
                            ? '${startDate!.year}.${startDate!.month.toString().padLeft(2, '0')}.${startDate!.day.toString().padLeft(2, '0')}'
                            : '${startDate!.year}.${startDate!.month.toString().padLeft(2, '0')}.${startDate!.day.toString().padLeft(2, '0')} — ${endDate!.year}.${endDate!.month.toString().padLeft(2, '0')}.${endDate!.day.toString().padLeft(2, '0')}')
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
            // 결제할 총액 — 박수·인원을 고르면 바로 바뀐다 (가격은 "1박", "1인" 같은 단위 가격이라 총액을 따로 보여 준다)
            if (startDate != null && endDate != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(12)),
                // 큰 글씨·좁은 폰에서도 넘치지 않게 계산식은 둘째 줄에
                child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Row(children: [
                    const Expanded(child: Text('결제 예정 금액', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark))),
                    Text('₩${formatWon(estimateBookingTotal(item.category, selectedOption.price, selectedOption.capacity, headcount, startDate!, endDate!))}',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.primary)),
                  ]),
                  if (bookingTotalBreakdown(item.category, headcount, startDate!, endDate!) case final how?)
                    Text('₩${formatWon(selectedOption.price)} $how', style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                ]),
              ),
            ],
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
                  final ({String id, int? price}) created;
                  try {
                    created = await ApiService.createReservationWithPrice(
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
                    reservationId: created.id,
                    title: item.title,
                    optionName: selectedOption.name,
                    hostName: item.hostName,
                    schedule: startDate == endDate ? d(startDate!) : '${d(startDate!)} — ${d(endDate!)}',
                    headcount: headcount,
                    // 서버가 정한 금액 그대로 — 결제 준비에서 서버가 같은 금액인지 확인한다
                    amount: created.price ?? estimateBookingTotal(item.category, selectedOption.price, selectedOption.capacity, headcount, startDate!, endDate!),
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
                      // 결제하면 서버가 바로 확정한다 (통합테스트 I-32)
                      Expanded(child: Text('결제 완료! ${item.hostName} 예약이 확정됐어요 🎉', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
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
                          if (_reviews.isEmpty)
                            const Text('아직 리뷰가 없어요', style: TextStyle(fontSize: 12, color: AppColors.light))
                          else ...[
                            const Icon(Icons.star_rounded, size: 14, color: AppColors.yellow),
                            const SizedBox(width: 3),
                            Text(_score, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
                            Text(' (${_reviews.length}개 리뷰)', style: const TextStyle(fontSize: 12, color: AppColors.light)),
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

                      // ── 옵션(세부 서비스) — 고르는 곳이라는 게 보이게: 제목에 무엇을 고르는지, 카드마다 "선택" 버튼 ──────────────
                      // (팀 테스트 11/11: "옵션"이라는 말과 화살표만으로는 눌러서 예약하는 곳인지 알기 어려웠다)
                      if (item.options.isNotEmpty) ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(_optionHeading(item.category), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
                            const SizedBox(width: 6),
                            Text('${item.options.length}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.primary)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _ownerView ? '손님에게 이렇게 보여요' : '카드를 누르면 사진·편의시설을 보고, 선택을 누르면 바로 날짜를 골라요',
                          style: const TextStyle(fontSize: 11.5, color: AppColors.light, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 12),
                        ...item.options.map(_buildOptionCard),
                        const SizedBox(height: 10),
                      ],

                      // ── 주요 시설/특징 — 같은 크기의 두 줄 타일로 (글자 길이마다 크기가 달랐던 알약 모양은 들쭉날쭉해 보였다, 팀 테스트 11/11) ──
                      if (item.highlights.isNotEmpty) ...[
                      const Text('주요 시설 및 특징', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
                      const SizedBox(height: 12),
                      LayoutBuilder(builder: (context, box) {
                        final tileWidth = (box.maxWidth - 8) / 2;
                        return Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final h in item.highlights)
                              Container(
                                width: tileWidth,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AppColors.border, width: 1.5),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 30, height: 30,
                                      decoration: BoxDecoration(color: item.tagColor.withAlpha(26), borderRadius: BorderRadius.circular(9)),
                                      child: Icon(_highlightIcon(h), size: 16, color: item.tagColor),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(h, maxLines: 2, overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12.5, color: AppColors.dark, fontWeight: FontWeight.w700, height: 1.3)),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        );
                      }),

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
                                child: Text('${_reviews.length}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: AppColors.primary)),
                              ),
                            ],
                          ),
                          if (_reviews.isNotEmpty)
                            Row(
                              children: [
                                const Icon(Icons.star_rounded, size: 14, color: AppColors.yellow),
                                const SizedBox(width: 3),
                                Text(_score, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.dark)),
                              ],
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      // ✅ 리뷰가 없을 때 빈 칸 대신 안내
                      if (_reviews.isEmpty)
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
                      if (_reviews.isNotEmpty) Builder(builder: (ctx) {
                        final avg = _reviews.map((r) => r.rating).reduce((a, b) => a + b) / _reviews.length;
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
                                  Text('${_reviews.length}개', style: const TextStyle(fontSize: 10, color: AppColors.light, fontWeight: FontWeight.w600)),
                                ],
                              ),
                              const SizedBox(width: 16),
                              // 별점 분포 바
                              Expanded(
                                child: Column(
                                  children: List.generate(5, (i) {
                                    final star = 5 - i;
                                    final cnt = _reviews.where((r) => r.rating.round() == star).length;
                                    final ratio = _reviews.isEmpty ? 0.0 : cnt / _reviews.length;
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
                      if (_reviews.length > 1)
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
                            // 비슷한 서비스 → 지금 상세를 닫고 새 상세를 연다.
                            // 닫히는 이 화면의 context로 나중에 pop하면 오류가 나서 새 상세의 뒤로 버튼이 먹지 않았다 (Q313)
                            // → Navigator를 닫기 전에 잡아 두고 그걸로 열고 닫는다
                            final nav = Navigator.of(context);
                            widget.onBack();
                            nav.push(SlideRoute(page: ServiceDetailPage(
                              item: s,
                              onBack: () => nav.pop(),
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
                  // 가격 옵션이 없는 곳은 바로 예약할 수 없다 — 누르면 막히는 "예약하기" 대신, 할 수 있는 일(요청 올리고 제안 받기)을 버튼으로
                  // (팀 테스트 11/11: 예약하기를 누르면 "옵션이 아직 등록되지 않았어요"만 떴다)
                  if (widget.item.options.isEmpty)
                    Expanded(
                      child: ElevatedButton(
                        onPressed: widget.onRequestQuote,
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          backgroundColor: AppColors.dark,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          elevation: 0,
                        ),
                        child: const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('요청 올리고 제안 받기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
                            SizedBox(height: 1),
                            Text('아직 바로 예약 가격이 없는 곳이에요', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.white70)),
                          ],
                        ),
                      ),
                    )
                  else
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
                    // 큰 글씨에서 한 줄이면 "최대 40…"처럼 인원이 잘린다 — 두 줄까지
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text('₩${formatWon(o.price)}${unit.isEmpty ? '' : ' / $unit'}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.primary)),
                ],
              ),
            ),
            // 손님에게는 바로 이 옵션으로 날짜를 고르는 버튼, 사장님(내 서비스 보기)에게는 자세히 보기 화살표
            if (_ownerView)
              const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.light)
            else
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: ElevatedButton(
                  onPressed: () => _showBookingSheet(preselected: o),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    minimumSize: const Size(0, 36),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    elevation: 0,
                  ),
                  child: const Text('선택', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 옵션 목록 제목 — 무엇을 고르는지 카테고리 말로
  static String _optionHeading(String category) => switch (category) {
    '펜션' => '객실 선택',
    '전세버스' => '차량 선택',
    '식당' => '메뉴·자리 선택',
    '워크숍' || '파티룸' => '공간 선택',
    _ => '옵션 선택',
  };

  /// 시설·특징 이름에 맞는 아이콘
  static IconData _highlightIcon(String h) {
    if (h.contains('주차')) return Icons.local_parking_rounded;
    if (h.contains('바비큐') || h.contains('바베큐') || h.contains('취사') || h.contains('그릴')) return Icons.outdoor_grill_rounded;
    if (h.contains('수영') || h.contains('풀')) return Icons.pool_rounded;
    if (h.contains('족구') || h.contains('운동') || h.contains('축구') || h.contains('체육')) return Icons.sports_soccer_rounded;
    if (h.contains('노래') || h.contains('음향') || h.contains('마이크')) return Icons.mic_rounded;
    if (h.contains('빔') || h.contains('프로젝터') || h.contains('스크린') || h.contains('TV')) return Icons.tv_rounded;
    if (h.contains('와이파이') || h.contains('WiFi') || h.contains('wifi')) return Icons.wifi_rounded;
    if (h.contains('버스') || h.contains('픽업')) return Icons.directions_bus_rounded;
    if (h.contains('뷰') || h.contains('전망') || h.contains('호수') || h.contains('바다') || h.contains('계곡')) return Icons.landscape_rounded;
    if (h.contains('명') || h.contains('인원') || h.contains('단체')) return Icons.group_rounded;
    if (h.contains('단독') || h.contains('전용') || h.contains('프라이빗')) return Icons.lock_rounded;
    if (h.contains('반려')) return Icons.pets_rounded;
    if (h.contains('주방') || h.contains('식사') || h.contains('조식')) return Icons.restaurant_rounded;
    return Icons.check_circle_rounded;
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

