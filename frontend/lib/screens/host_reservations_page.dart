import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../core/korean_text.dart';
import '../services/api_service.dart';
import '../models/models.dart';
import '../widgets/cancel_reservation_dialog.dart';
import '../widgets/common.dart';
import '../models/reverse_data.dart' show postsRevision;

const _kStatusLabel = {
  'PENDING': '대기중', 'CONFIRMED': '확정됨', 'CANCELLED': '취소됨',
};
const _kStatusColor = {
  'PENDING': AppColors.orange, 'CONFIRMED': AppColors.successGreen, 'CANCELLED': AppColors.light,
};

class HostReservationsPage extends StatefulWidget {
  final VoidCallback onBack;
  /// 손님과의 채팅방 열기 (견적 수락 예약은 견적을 보낼 때 생긴 방이 있다)
  final void Function(String guestName, {String? postId})? onNavigateToChat;
  const HostReservationsPage({super.key, required this.onBack, this.onNavigateToChat});
  @override
  State<HostReservationsPage> createState() => _HostReservationsPageState();
}

class _HostReservationsPageState extends State<HostReservationsPage> {
  List<Map<String, dynamic>> _reservations = [];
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
      final list = await ApiService.fetchHostReservations();
      if (mounted) setState(() { _reservations = list; _loading = false; });
    } catch (_) {
      if (mounted) setState(() { _failed = true; _loading = false; });
    }
  }

  final _confirming = <String>{}; // 확정을 두 번 눌러도 한 번만 보낸다 (두 번째는 "대기 아님"으로 실패 안내가 떴다)

  Future<void> _confirm(Map<String, dynamic> r) async {
    final id = '${r['reservationId']}';
    if (!_confirming.add(id)) return;
    Object? failure;
    try {
      await ApiService.confirmReservation(id);
      postsRevision.value++; // 홈 "확정 대기 N건"도 바로 줄어든다
    } catch (e) {
      failure = e;
    }
    _confirming.remove(id);
    if (!mounted) return;
    if (failure != null) {
      // 그사이 손님이 결제(자동 확정)·취소했을 수 있다 — 서버가 준 이유와 함께 카드를 최신 상태로
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(failure is ApiException ? '${failure.message} · 예약 상태를 다시 불러왔어요' : '예약 확정에 실패했어요. 예약 상태를 다시 불러왔어요'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: Duration(seconds: 2),
      ));
      await _load();
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('예약을 확정했어요! 🎉'),
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.successGreen,
      duration: Duration(seconds: 2),
    ));
    await _load();
  }

  /// 대기 중인 예약은 거절, 확정된 예약은 취소 — 호스트가 취소하면 게스트에게 전액 환불된다
  Future<void> _cancel(Map<String, dynamic> r, {required String title, required String actionLabel}) async {
    final done = await showCancelReservationDialog(context, reservationId: '${r['reservationId']}', title: title, actionLabel: actionLabel);
    if (done && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    // 이용일이 지난 대기 예약은 확정하면 손님이 취소·환불도 못 하는 예약이 된다 — 확정 대기에서 빼고 "기간 지남"으로 (통합테스트 I-07)
    bool actionable(Map<String, dynamic> r) => r['reservationStatus'] == 'PENDING' && !reservationStarted(r['startDate'] as String?);
    final pending = _reservations.where(actionable).toList();
    // 처리한 예약은 이용일 최근 순 (서버 순서 그대로면 11/01·10/31·11/13처럼 섞였다)
    final others = _reservations.where((r) => !actionable(r)).toList()
      ..sort((a, b) => '${b['startDate'] ?? ''}'.compareTo('${a['startDate'] ?? ''}'));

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
                  const Text('받은 예약 요청', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
                ],
              ),
            ),
            Container(height: 1, color: AppColors.border),
            Expanded(
              child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _failed
                  ? ErrorView(message: '받은 예약을 불러오지 못했어요', onRetry: _load)
                : _reservations.isEmpty
                  ? _buildEmpty()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                        padding: const EdgeInsets.all(18),
                        children: [
                          if (pending.isNotEmpty) ...[
                            const Text('확정 대기중', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.dark)),
                            const SizedBox(height: 10),
                            ...pending.map((r) => _buildCard(r, actionable: true)),
                            const SizedBox(height: 18),
                          ],
                          if (others.isNotEmpty) ...[
                            const Text('처리한 예약', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.dark)),
                            const SizedBox(height: 10),
                            ...others.map((r) => _buildCard(r, actionable: false)),
                          ],
                        ],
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
        const Icon(Icons.event_available_outlined, size: 48, color: AppColors.light),
        const SizedBox(height: 12),
        const Center(child: Text('아직 받은 예약 요청이 없어요', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.mid))),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(keepWords('손님이 내 서비스를 바로 예약하거나 내 견적을 수락하면 여기에 들어와요'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600, height: 1.5)),
        ),
      ],
    );
  }

  Widget _buildCard(Map<String, dynamic> r, {required bool actionable}) {
    final status = r['reservationStatus'] as String? ?? 'PENDING';
    // 견적 수락으로 확정됐어도 손님이 아직 결제하지 않았으면 "결제 대기" — "확정됨"이면 준비를 시작해 버릴 수 있다
    final awaitingPay = status == 'CONFIRMED' && (r['paymentStatus'] ?? 'PENDING') == 'PENDING';
    final lapsed = status == 'PENDING' && reservationStarted(r['startDate'] as String?);
    // 결제까지 끝나고 이용 마지막 날이 지난 예약 — "확정됨"보다 "이용 완료"가 지금 상태다
    final used = status == 'CONFIRMED' && r['paymentStatus'] == 'PAID' && reservationStarted((r['endDate'] ?? r['startDate']) as String?);
    final statusColor = lapsed || used ? AppColors.light : awaitingPay ? AppColors.orange : _kStatusColor[status] ?? AppColors.mid;
    final statusLabel = lapsed ? '기간 지남' : used ? '이용 완료' : awaitingPay ? '손님 결제 대기' : _kStatusLabel[status] ?? status;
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
                child: Text(r['serviceTitle'] as String? ?? r['optionName'] as String? ?? '', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.dark)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: statusColor.withAlpha(31), borderRadius: BorderRadius.circular(20)),
                child: Text(statusLabel, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: statusColor)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // 견적 수락 예약(quoteId)은 서버가 요청 제목을 서비스·옵션 자리 둘 다에 준다 — 같은 제목이 두 줄 나오지 않게 어떻게 생긴 예약인지로
          Text(
            r['quoteId'] != null || r['serviceTitle'] == null ? '견적 수락으로 생긴 예약' : r['optionName'] as String? ?? '',
            style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 10),
          _buildRow('예약자', r['guestName'] as String? ?? '알 수 없음'),
          const SizedBox(height: 6),
          _buildRow('일정', reservationPeriod(r['startDate'] as String?, r['endDate'] as String?)),
          const SizedBox(height: 6),
          _buildRow('인원', '${r['headcount']}명'),
          const SizedBox(height: 6),
          _buildRow('금액', '₩${formatWon(r['price'] as int? ?? 0)}'),
          const SizedBox(height: 6),
          _buildRow('결제', paymentStatusLabel(r['paymentStatus'] as String?)),
          if (r['refundAmount'] != null) ...[
            const SizedBox(height: 6),
            _buildRow('환불', '₩${formatWon(r['refundAmount'] as int)}'),
          ],
          if (r['reservationStatus'] == 'CONFIRMED') ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                // 손님 쪽 예약 카드에는 "사장님과 채팅"이 있는데 사장님 쪽엔 손님에게 연락할 길이 없었다 (결제 안내·일정 조율)
                if (r['quoteId'] != null && r['postId'] != null && r['guestName'] != null && widget.onNavigateToChat != null)
                  TextButton(
                    onPressed: () => widget.onNavigateToChat!(r['guestName'] as String, postId: '${r['postId']}'),
                    child: const Text('손님과 채팅', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800, fontSize: 12)),
                  ),
                // 이용이 시작·종료된 예약은 서버가 취소를 막는다 — 지난 예약(시연 리뷰 장면 포함)에 누르면 오류만 났다 (에뮬레이터 전시 점검 11/15)
                if (!reservationStarted(r['startDate'] as String?))
                  TextButton(
                    onPressed: () => _cancel(r, title: '예약 취소', actionLabel: '취소하기'),
                    child: const Text('예약 취소', style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w700, fontSize: 12)),
                  ),
              ],
            ),
          ],
          if (actionable) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _cancel(r, title: '예약 거절', actionLabel: '거절하기'),
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44), side: const BorderSide(color: AppColors.border, width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    child: const Text('거절', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.mid)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: () => _confirm(r),
                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.successGreen, minimumSize: const Size.fromHeight(44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), elevation: 0),
                    child: const Text('예약 확정하기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white)),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRow(String label, String value) {
    return Row(
      children: [
        // 고정 폭(48)이면 큰 글씨에서 "예약자"가 폭을 넘어 값과 붙었다("예약자손님") — 라벨은 필요한 만큼, 최소 48
        ConstrainedBox(constraints: const BoxConstraints(minWidth: 48), child: Text(label, maxLines: 1, style: const TextStyle(fontSize: 12, color: AppColors.light, fontWeight: FontWeight.w600))),
        const SizedBox(width: 8),
        Expanded(child: Text(value, style: const TextStyle(fontSize: 12, color: AppColors.dark, fontWeight: FontWeight.w700))),
      ],
    );
  }
}
