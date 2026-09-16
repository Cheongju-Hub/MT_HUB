import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';

const _kStatusLabel = {
  'PENDING': '대기중', 'CONFIRMED': '확정됨', 'CANCELLED': '취소됨',
};
const _kStatusColor = {
  'PENDING': AppColors.orange, 'CONFIRMED': AppColors.successGreen, 'CANCELLED': AppColors.light,
};

class HostReservationsPage extends StatefulWidget {
  final VoidCallback onBack;
  const HostReservationsPage({super.key, required this.onBack});
  @override
  State<HostReservationsPage> createState() => _HostReservationsPageState();
}

class _HostReservationsPageState extends State<HostReservationsPage> {
  List<Map<String, dynamic>> _reservations = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await ApiService.fetchHostReservations();
    if (!mounted) return;
    setState(() { _reservations = list; _loading = false; });
  }

  Future<void> _confirm(Map<String, dynamic> r) async {
    final ok = await ApiService.confirmReservation('${r['reservationId']}');
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('예약 확정에 실패했어요'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: Duration(seconds: 2),
      ));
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

  void _showRejectDialog(Map<String, dynamic> r) {
    final reasonCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('예약 거절', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('이 예약 요청을 거절할까요? 사유를 남기면 게스트에게 전달돼요.', style: TextStyle(fontSize: 13, color: AppColors.mid)),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: '거절 사유 (선택)',
                filled: true,
                fillColor: AppColors.bg,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.all(12),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('닫기', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700))),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ApiService.cancelReservation('${r['reservationId']}', reason: reasonCtrl.text);
                await _load();
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text('예약 거절에 실패했어요: $e'),
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: AppColors.orange,
                ));
              }
            },
            child: const Text('거절하기', style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pending = _reservations.where((r) => r['reservationStatus'] == 'PENDING').toList();
    final others = _reservations.where((r) => r['reservationStatus'] != 'PENDING').toList();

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
                  IconButton(icon: const Icon(Icons.chevron_left, color: AppColors.mid, size: 26), onPressed: widget.onBack),
                  const Text('받은 예약 요청', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
                ],
              ),
            ),
            Container(height: 1, color: AppColors.border),
            Expanded(
              child: _loading
                ? const Center(child: CircularProgressIndicator())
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
                            const Text('지난 예약', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.dark)),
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
      children: const [
        SizedBox(height: 100),
        Icon(Icons.event_available_outlined, size: 48, color: AppColors.light),
        SizedBox(height: 12),
        Center(child: Text('아직 받은 예약 요청이 없어요', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.mid))),
      ],
    );
  }

  Widget _buildCard(Map<String, dynamic> r, {required bool actionable}) {
    final status = r['reservationStatus'] as String? ?? 'PENDING';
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
                child: Text(r['serviceTitle'] as String? ?? r['optionName'] as String? ?? '', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.dark)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: statusColor.withAlpha(31), borderRadius: BorderRadius.circular(20)),
                child: Text(_kStatusLabel[status] ?? status, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: statusColor)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(r['optionName'] as String? ?? '', style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 10),
          _buildRow('예약자', r['guestName'] as String? ?? '알 수 없음'),
          const SizedBox(height: 6),
          _buildRow('일정', '${(r['startDate'] as String? ?? '').replaceAll('-', '.')} — ${(r['endDate'] as String? ?? '').replaceAll('-', '.')}'),
          const SizedBox(height: 6),
          _buildRow('인원', '${r['headcount']}명'),
          const SizedBox(height: 6),
          _buildRow('금액', '₩${formatWon(r['price'] as int? ?? 0)}'),
          const SizedBox(height: 6),
          _buildRow('결제', r['paymentStatus'] == 'PAID' ? '결제완료' : '결제대기'),
          if (actionable) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _showRejectDialog(r),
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
        SizedBox(width: 48, child: Text(label, style: const TextStyle(fontSize: 12, color: AppColors.light, fontWeight: FontWeight.w600))),
        Expanded(child: Text(value, style: const TextStyle(fontSize: 12, color: AppColors.dark, fontWeight: FontWeight.w700))),
      ],
    );
  }
}
