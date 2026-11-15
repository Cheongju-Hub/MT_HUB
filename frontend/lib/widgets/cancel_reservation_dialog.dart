import 'dart:async';

import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import 'common.dart';
import '../models/reverse_data.dart' show postsRevision;

/// 예약 취소 확인 — 환불 예상 금액을 먼저 보여주고 취소한다 (게스트·호스트 공용).
/// 취소했으면 true를 돌려준다.
Future<bool> showCancelReservationDialog(
  BuildContext context, {
  required String reservationId,
  String title = '예약 취소',
  String actionLabel = '취소하기',
}) async {
  final done = await showDialog<bool>(
    context: context,
    builder: (_) => _CancelDialog(reservationId: reservationId, title: title, actionLabel: actionLabel),
  );
  return done ?? false;
}

class _CancelDialog extends StatefulWidget {
  final String reservationId;
  final String title;
  final String actionLabel;
  const _CancelDialog({required this.reservationId, required this.title, required this.actionLabel});

  @override
  State<_CancelDialog> createState() => _CancelDialogState();
}

class _CancelDialogState extends State<_CancelDialog> with WidgetsBindingObserver {
  final _reasonCtrl = TextEditingController();
  // 작은 폰에서 사유 칸을 누르면 키보드가 창을 줄여, 칸이 환불 안내 아래로 가려진 채 글을 쓰게 됐다 —
  // 사유 칸에 포커스가 있는 동안 화면 크기가 바뀌면(키보드가 올라오면) 칸이 보이게 내린다
  final _reasonFocus = FocusNode();
  final _reasonKey = GlobalKey();
  RefundPreview? _preview;
  String? _loadError;
  String? _submitError;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
    WidgetsBinding.instance.addObserver(this);
  }

  // 키보드가 올라오는 동안 크기 변화가 여러 번 오고, 창(Dialog)도 키보드 위로 100ms 동안 움직이며 줄어든다 —
  // 마지막 변화 뒤 창이 다 줄어든 다음에 한 번 내린다
  Timer? _revealTimer;

  @override
  void didChangeMetrics() {
    if (!_reasonFocus.hasFocus) return;
    _revealTimer?.cancel();
    _revealTimer = Timer(const Duration(milliseconds: 250), () {
      final ctx = _reasonKey.currentContext;
      if (mounted && ctx != null && ctx.mounted) Scrollable.ensureVisible(ctx, alignment: 1, duration: const Duration(milliseconds: 150));
    });
  }

  @override
  void dispose() {
    _revealTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _reasonCtrl.dispose();
    _reasonFocus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final preview = await ApiService.fetchRefundPreview(widget.reservationId);
      if (mounted) setState(() => _preview = preview);
    } catch (e) {
      if (mounted) setState(() => _loadError = e is ApiException ? e.message : '환불 금액을 불러오지 못했어요');
    }
  }

  Future<void> _submit() async {
    setState(() { _submitting = true; _submitError = null; });
    try {
      await ApiService.cancelReservation(widget.reservationId, reason: _reasonCtrl.text);
      postsRevision.value++; // 홈 진행 중·사장님 확정 대기 수도 바로 (전에는 30초 동안 취소된 예약에 "결제하기"가 남았다)
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _submitError = e is ApiException ? e.message : '취소하지 못했어요. 다시 시도해주세요';
        });
      }
    }
  }

  Widget _row(String label, String value, {bool strong = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
        const SizedBox(width: 12),
        // "사장님 취소 · 전액 환불"처럼 긴 값이 폭 390 폰의 대화상자에서 넘치던 것 — 길면 오른쪽 정렬로 줄바꿈
        Flexible(child: Text(value, textAlign: TextAlign.end, style: TextStyle(fontSize: strong ? 15 : 12, fontWeight: strong ? FontWeight.w900 : FontWeight.w700, color: strong ? AppColors.primary : AppColors.dark))),
      ],
    ),
  );

  Widget _buildRefund(RefundPreview p) {
    if (!p.paid) {
      return const Text('아직 결제하지 않은 예약이라 청구되는 금액이 없어요.', style: TextStyle(fontSize: 13, color: AppColors.mid));
    }
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          _row('결제 금액', '₩${formatWon(p.paidAmount)}'),
          if (p.cancelledByHost)
            _row('환불 규정', '사장님 취소 · 전액 환불')
          else
            _row('환불 규정', '${p.daysBeforeStart == null ? '' : '이용 ${p.daysBeforeStart}일 전 · '}${p.refundPercent}%'),
          const Divider(height: 14, color: AppColors.border),
          _row('환불 예정 금액', '₩${formatWon(p.refundAmount)}', strong: true),
          if (p.refundAmount == 0) ...[
            const SizedBox(height: 6),
            const Text('이용 당일 취소는 환불되지 않아요.', style: TextStyle(fontSize: 11, color: AppColors.orange, fontWeight: FontWeight.w700)),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    final canCancel = p != null && p.cancellable;
    // 보내는 중에는 닫히지 않게 — 바깥을 눌러 닫으면 서버에선 취소됐는데 목록은 그대로였다
    return PopScope(
      canPop: !_submitting,
      child: AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w900)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_loadError != null) ...[
              Text(_loadError!, style: const TextStyle(fontSize: 13, color: AppColors.orange, fontWeight: FontWeight.w700)),
              TextButton(onPressed: _load, child: const Text('다시 시도')),
            ] else if (p == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))),
              )
            else if (!p.cancellable)
              Text(p.reason ?? '취소할 수 없는 예약이에요.', style: const TextStyle(fontSize: 13, color: AppColors.mid))
            else ...[
              _buildRefund(p),
              const SizedBox(height: 12),
              TextField(
                key: _reasonKey,
                focusNode: _reasonFocus,
                controller: _reasonCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: '사유 (선택) — 상대방에게 전달돼요',
                  hintStyle: const TextStyle(fontSize: 12, color: AppColors.light),
                  filled: true,
                  fillColor: AppColors.bg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  contentPadding: const EdgeInsets.all(12),
                ),
              ),
              if (_submitError != null) ...[
                const SizedBox(height: 8),
                Text(_submitError!, style: const TextStyle(fontSize: 12, color: AppColors.orange, fontWeight: FontWeight.w700)),
              ],
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('닫기', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700)),
        ),
        if (canCancel)
          TextButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(widget.actionLabel, style: const TextStyle(color: AppColors.orange, fontWeight: FontWeight.w900)),
          ),
      ],
    ),
    );
  }
}
