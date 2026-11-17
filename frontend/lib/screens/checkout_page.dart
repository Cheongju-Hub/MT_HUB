import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/theme.dart';
import '../core/korean_text.dart';
import '../widgets/confetti.dart';
import '../models/payment.dart';
import '../models/reverse_data.dart' show postsRevision;
import '../services/api_service.dart';
import '../services/payment_gateway.dart';
import '../widgets/common.dart';

// ════════════════════════════════════════════════
// 결제 화면 — 주문 확인 → 결제 수단 → 약관 동의 → 결제 → 완료 영수증
//  · 성공하면 PaymentReceipt를 돌려주며 닫힌다 (취소·뒤로가기는 null)
//  · 사용 예) final receipt = await openCheckout(context, order);
//  · 명세: docs/payment_api.md
// ════════════════════════════════════════════════
Future<PaymentReceipt?> openCheckout(BuildContext context, CheckoutOrder order) {
  return Navigator.of(context).push<PaymentReceipt>(SlideRoute(page: CheckoutPage(order: order)));
}

class CheckoutPage extends StatefulWidget {
  final CheckoutOrder order;
  const CheckoutPage({super.key, required this.order});

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

enum _Step { prepare, pg, confirm }

class _CheckoutPageState extends State<CheckoutPage> {
  static const _prefKey = 'last_pay_method';
  static const _terms = [
    ('결제대행 서비스 이용약관 동의', '결제는 결제대행사(PG)를 통해 처리되며, 결제 정보는 SPACE HUB에 저장되지 않아요.'),
    ('개인정보 제3자 제공 동의', '예약 확인을 위해 이름·연락처·예약 정보가 해당 사장님께 제공돼요.'),
    // 서버 RefundPolicy 기본값(refund.tiers)과 같다 — 바뀌면 여기와 마이 > 이용약관·자주 묻는 질문도 고친다
    ('취소·환불 규정 확인', '이용일 7일 전까지 취소하면 전액, 3~6일 전 70%, 1~2일 전 50%를 환불하고 당일 취소는 환불되지 않아요. 사장님이 취소하면 전액 환불돼요.'),
  ];

  PayMethod? _method;
  String? _cardCompany;
  int _installment = 0;
  final _agreed = List<bool>.filled(_terms.length, false);
  _Step? _step; // null이면 대기 중
  PaymentReceipt? _receipt;

  int get _amount => widget.order.amount;
  bool get _allAgreed => _agreed.every((a) => a);
  /// 실제 결제는 토스 결제창에서 카드사·할부를 고른다. Mock 모드에만 앱 안에 선택지가 있다
  bool get _choosesCardInApp => ApiService.isMockMode;
  bool get _canPay => _method != null && _allAgreed && (_method != PayMethod.card || !_choosesCardInApp || _cardCompany != null);

  @override
  void initState() {
    super.initState();
    _restoreLastMethod();
  }

  Future<void> _restoreLastMethod() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final m = PayMethod.fromCode(prefs.getString(_prefKey));
      if (m != null && mounted && _method == null) setState(() => _method = m);
    } catch (_) {}
  }

  Future<void> _saveLastMethod(PayMethod m) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, m.code);
    } catch (_) {}
  }

  String? get _methodDetail {
    if (_method != PayMethod.card || _cardCompany == null) return null;
    return '$_cardCompany카드 · ${_installment == 0 ? '일시불' : '$_installment개월'}';
  }

  /// 결제가 실패한 것처럼 보여도 서버에서는 끝났을 수 있다 — 승인 응답이 오는 길에 끊겼거나(타임아웃),
  /// 그 뒤 다시 누르면 "이미 결제된 예약"이 된다. 예약 상태를 한 번 더 보고 결제됐으면 완료로 처리한다
  Future<PaymentReceipt?> _paidOnServer(PayMethod method, String? paymentId) async {
    try {
      final list = await ApiService.fetchMyReservations();
      final r = list.where((e) => '${e['reservationId']}' == widget.order.reservationId).firstOrNull;
      if (r == null || r['paymentStatus'] != 'PAID') return null;
      return PaymentReceipt(
        paymentId: paymentId ?? '',
        reservationId: widget.order.reservationId,
        method: method,
        methodDetail: _methodDetail,
        amount: (r['price'] as num?)?.toInt() ?? _amount,
        approvedAt: clock.now(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _pay() async {
    if (!_canPay || _step != null) return;
    final method = _method!;
    PaymentPrepare? prepared;
    try {
      setState(() => _step = _Step.prepare);
      final prepare = await ApiService.preparePayment(
        reservationId: widget.order.reservationId,
        method: method,
        amount: _amount,
        cardCompany: _cardCompany,
        installment: _installment,
      );
      if (prepare.amount != _amount) {
        throw const PaymentException('결제 금액이 변경됐어요. 예약 내역에서 금액을 확인해주세요.');
      }
      prepared = prepare;

      if (!mounted) return;
      setState(() => _step = _Step.pg);
      final paymentKey = await PaymentGateway.request(
        prepare: prepare,
        method: method,
        cardCompany: _cardCompany,
        installment: _installment,
      );

      if (!mounted) return;
      setState(() => _step = _Step.confirm);
      final receipt = await ApiService.confirmPayment(
        reservationId: widget.order.reservationId,
        prepare: prepare,
        method: method,
        paymentKey: paymentKey,
        methodDetail: _methodDetail,
      );
      _saveLastMethod(method);
      // 홈 "진행 중" 카드가 결제 뒤에도 "₩… 결제하기"로 남아 있었다 — 홈·탐색이 예약을 다시 불러오게 알린다 (Q286)
      postsRevision.value++;
      if (!mounted) return;
      setState(() {
        _step = null;
        _receipt = receipt;
      });
    } catch (e) {
      if (!mounted) return;
      final failedAt = _step;
      final canceled = e is PaymentException && e.canceled;
      // 준비(이미 결제됨)·승인 단계에서 실패하면 서버 결과를 다시 확인한다. 결제창을 닫은 경우는 결제가 없다
      if (!canceled && failedAt != _Step.pg) {
        final recovered = await _paidOnServer(method, prepared?.paymentId);
        if (!mounted) return;
        if (recovered != null) {
          _saveLastMethod(method);
          postsRevision.value++;
          setState(() {
            _step = null;
            _receipt = recovered;
          });
          return;
        }
      }
      setState(() => _step = null);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(canceled
            ? '결제를 취소했어요'
            : (e is PaymentException ? e.message : '결제에 실패했어요. 잠시 후 다시 시도해주세요.')),
        behavior: SnackBarBehavior.floating,
        backgroundColor: canceled ? AppColors.dark : AppColors.orange,
        duration: const Duration(seconds: 3),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final receipt = _receipt;
    return PopScope(
      canPop: _step == null && receipt == null, // 완료 화면은 직접 닫아 영수증을 넘긴다 — 전엔 뒤로가기면 "결제 안 함"으로 처리됐다
      onPopInvokedWithResult: (didPop, _) {
        // 완료 화면에서 뒤로가기를 눌러도 결제 결과는 전달
        if (!didPop && receipt != null) Navigator.of(context).pop(receipt);
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: receipt != null
            ? null
            : AppBar(
                backgroundColor: AppColors.surface,
                surfaceTintColor: AppColors.surface,
                elevation: 0,
                centerTitle: true,
                leading: IconButton(
  tooltip: '뒤로',
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: AppColors.dark),
                  onPressed: _step == null ? () => Navigator.of(context).pop() : null,
                ),
                title: const Text('결제하기', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
              ),
        body: Stack(
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: receipt != null ? _SuccessView(key: const ValueKey('done'), receipt: receipt, order: widget.order) : _buildForm(),
            ),
            if (_step != null) _ProcessingOverlay(step: _step!),
          ],
        ),
        bottomNavigationBar: receipt != null ? null : _buildPayBar(),
      ),
    );
  }

  // ── 결제 폼 ────────────────────────────────────
  Widget _buildForm() {
    return ListView(
      key: const ValueKey('form'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        _section('주문 정보', _buildOrder()),
        const SizedBox(height: 12),
        _section('결제 수단', _buildMethods()),
        const SizedBox(height: 12),
        _section('결제 금액', _buildAmount()),
        const SizedBox(height: 12),
        _section(null, _buildTerms()),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_rounded, size: 13, color: AppColors.light),
            const SizedBox(width: 4),
            Flexible(child: Text( // 큰 글씨에서 한 줄을 넘쳐(10px) 두 줄로
              keepWords(ApiService.isMockMode ? '테스트 모드 — 실제 결제가 이루어지지 않아요' : '결제 정보는 결제대행사를 통해 안전하게 처리돼요'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w400, color: AppColors.light),
            )),
          ],
        ),
      ],
    );
  }

  Widget _section(String? title, Widget child) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppStyles.card(radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Text(title, style: AppTextStyles.heading),
            const SizedBox(height: 14),
          ],
          child,
        ],
      ),
    );
  }

  Widget _buildOrder() {
    final o = widget.order;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(o.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
        if (o.optionName != null) ...[
          const SizedBox(height: 3),
          Text(o.optionName!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: AppColors.mid)),
        ],
        const SizedBox(height: 12),
        if (o.hostName != null) _infoRow(Icons.storefront_rounded, o.hostName!),
        if (o.schedule != null) _infoRow(Icons.calendar_today_rounded, o.schedule!),
        if (o.headcount != null) _infoRow(Icons.group_rounded, '${o.headcount}명'),
      ],
    );
  }

  Widget _infoRow(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            Icon(icon, size: 14, color: AppColors.light),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.dark))),
          ],
        ),
      );

  Widget _buildMethods() {
    final easy = PayMethod.values.where((m) => m.easyPay).toList();
    final normal = PayMethod.values.where((m) => !m.easyPay).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('간편결제', style: AppTextStyles.label),
        const SizedBox(height: 8),
        _methodRow(easy),
        const SizedBox(height: 14),
        const Text('일반결제', style: AppTextStyles.label),
        const SizedBox(height: 8),
        _methodRow(normal),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          child: _method == PayMethod.card
              ? (_choosesCardInApp ? _buildCardOptions() : _hint('결제창에서 카드사와 할부를 선택해요'))
              : _method == PayMethod.transfer
                  ? _hint('결제창에서 은행을 선택하고 본인 계좌로 이체해요')
                  : _method == PayMethod.mobile
                      ? _hint('통신사 인증 후 휴대폰 요금과 함께 청구돼요')
                      : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  Widget _hint(String text) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12)),
          child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.mid)),
        ),
      );

  Widget _methodRow(List<PayMethod> methods) {
    return Row(
      children: [
        for (var i = 0; i < methods.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _MethodTile(
              method: methods[i],
              selected: _method == methods[i],
              onTap: () => setState(() => _method = methods[i]),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCardOptions() {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('카드사', style: AppTextStyles.label),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: kCardCompanies.map((c) {
              final on = _cardCompany == c;
              return GestureDetector(
                onTap: () => setState(() => _cardCompany = c),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: on ? AppColors.primary3 : AppColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: on ? AppColors.primary : AppColors.border, width: 1.5),
                  ),
                  child: Text(c, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: on ? AppColors.primary : AppColors.mid)),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          const Text('할부', style: AppTextStyles.label),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: AppStyles.input(),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: _installment,
                isExpanded: true,
                borderRadius: BorderRadius.circular(12),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark),
                items: (_amount >= kInstallmentMinAmount ? kInstallmentMonths : const [0])
                    .map((m) => DropdownMenuItem(value: m, child: Text(m == 0 ? '일시불' : '$m개월')))
                    .toList(),
                onChanged: (v) => setState(() => _installment = v ?? 0),
              ),
            ),
          ),
          if (_amount < kInstallmentMinAmount)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('5만원 이상부터 할부할 수 있어요', style: AppTextStyles.caption),
            ),
        ],
      ),
    );
  }

  Widget _buildAmount() {
    return Column(
      children: [
        _amountRow('예약 금액', '₩${formatWon(_amount)}'),
        const SizedBox(height: 8),
        const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider(height: 1, color: AppColors.border)),
        Row(
          children: [
            const Expanded(child: Text('최종 결제 금액', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.dark))),
            Text('₩${formatWon(_amount)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.primary)),
          ],
        ),
        // 단체 예약은 총무가 결제하고 회비를 나눠 걷는다 — 1인당 금액을 바로 보여 준다
        if (perPersonDues(_amount, widget.order.headcount) case final each?)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text('${widget.order.headcount}명 · 1인 약 ₩${formatWon(each)}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
            ),
          ),
      ],
    );
  }

  Widget _amountRow(String label, String value) => Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: AppColors.mid))),
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark)),
        ],
      );

  Widget _buildTerms() {
    return Column(
      children: [
        GestureDetector(
          onTap: () => setState(() {
            final v = !_allAgreed;
            for (var i = 0; i < _agreed.length; i++) {
              _agreed[i] = v;
            }
          }),
          behavior: HitTestBehavior.opaque,
          child: Row(
            children: [
              _CheckIcon(on: _allAgreed, big: true),
              const SizedBox(width: 10),
              Expanded(
                child: Text(keepWords('주문 내용을 확인했으며, 아래 내용에 모두 동의해요'),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.dark)),
              ),
            ],
          ),
        ),
        const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider(height: 1, color: AppColors.border)),
        for (var i = 0; i < _terms.length; i++)
          // 작은 폰·큰 글씨에서 긴 약관 이름이 "보기"를 덮지 않게 이름 칸만 줄바꿈되고, "보기"는 누르는 영역을 넓힌다
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _agreed[i] = !_agreed[i]),
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        _CheckIcon(on: _agreed[i]),
                        const SizedBox(width: 10),
                        Expanded(child: Text(keepWords('[필수] ${_terms[i].$1}'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.mid))),
                      ],
                    ),
                  ),
                ),
              ),
              GestureDetector(
                onTap: () => _showTerm(i),
                behavior: HitTestBehavior.opaque,
                child: const Padding(
                  padding: EdgeInsets.fromLTRB(12, 6, 0, 6),
                  child: Text('보기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.light, decoration: TextDecoration.underline)),
                ),
              ),
            ],
          ),
      ],
    );
  }

  void _showTerm(int i) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(_terms[i].$1, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        content: Text(_terms[i].$2, style: const TextStyle(fontSize: 13, color: AppColors.mid, height: 1.6)),
        actions: [
          TextButton(
            onPressed: () {
              setState(() => _agreed[i] = true);
              Navigator.pop(ctx);
            },
            child: const Text('동의', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
  }

  Widget _buildPayBar() {
    String? why;
    if (_method == null) {
      why = '결제 수단을 선택해주세요';
    } else if (_method == PayMethod.card && _choosesCardInApp && _cardCompany == null) {
      why = '카드사를 선택해주세요';
    } else if (!_allAgreed) {
      why = '약관에 동의해주세요';
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border, width: 1.5)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (why != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(why, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.light)),
              ),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: _canPay && _step == null ? _pay : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _method?.easyPay == true ? _method!.bg : AppColors.primary,
                  foregroundColor: _method?.easyPay == true ? _method!.fg : Colors.white,
                  disabledBackgroundColor: AppColors.border,
                  disabledForegroundColor: AppColors.light,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: Text(
                  _method?.easyPay == true
                      ? '${_method!.label}로 ₩${formatWon(_amount)} 결제'
                      : '₩${formatWon(_amount)} 결제하기',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════
// 부품
// ════════════════════════════════════════════════
class _MethodTile extends StatelessWidget {
  final PayMethod method;
  final bool selected;
  final VoidCallback onTap;
  const _MethodTile({required this.method, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 74,
        decoration: BoxDecoration(
          color: selected ? AppColors.primary3 : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? AppColors.primary : AppColors.border, width: selected ? 2 : 1.5),
        ),
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _MethodBadge(method: method),
                  const SizedBox(height: 6),
                  // 좁은 칸에서 "신용·체크…"로 잘리지 않게 글자를 줄여 다 보여 준다
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(method.label,
                          maxLines: 1,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: selected ? AppColors.primary : AppColors.dark)),
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              const Positioned(
                top: 6,
                right: 6,
                child: Icon(Icons.check_circle_rounded, size: 16, color: AppColors.primary),
              ),
          ],
        ),
      ),
    );
  }
}

/// 결제 수단 작은 배지 — 간편결제는 브랜드 색, 일반결제는 아이콘
class _MethodBadge extends StatelessWidget {
  final PayMethod method;
  const _MethodBadge({required this.method});

  static const _kakaoSymbol =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 18 18"><path fill="#191919" d="M9 1.5C4.58 1.5 1 4.32 1 7.8c0 2.24 1.49 4.21 3.74 5.32-.16.6-.6 2.2-.69 2.54-.11.42.15.42.32.3.13-.09 2.1-1.43 2.95-2.01.55.08 1.11.12 1.68.12 4.42 0 8-2.82 8-6.3S13.42 1.5 9 1.5z"/></svg>';
  static const _naverSymbol =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20"><path fill="#FFFFFF" d="M13.56 10.7 6.15 0H0v20h6.44V9.3L13.85 20H20V0h-6.44v10.7z"/></svg>';

  @override
  Widget build(BuildContext context) {
    Widget inner;
    switch (method) {
      case PayMethod.kakaopay:
        inner = SvgPicture.string(_kakaoSymbol, width: 15, height: 15);
      case PayMethod.naverpay:
        inner = SvgPicture.string(_naverSymbol, width: 10, height: 10);
      case PayMethod.tosspay:
        inner = const Text('toss', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -0.3));
      case PayMethod.card:
        inner = const Icon(Icons.credit_card_rounded, size: 16, color: AppColors.dark);
      case PayMethod.transfer:
        inner = const Icon(Icons.account_balance_rounded, size: 16, color: AppColors.dark);
      case PayMethod.mobile:
        inner = const Icon(Icons.smartphone_rounded, size: 16, color: AppColors.dark);
    }
    return Container(
      width: 34,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: method.bg, borderRadius: BorderRadius.circular(7)),
      child: inner,
    );
  }
}

class _CheckIcon extends StatelessWidget {
  final bool on;
  final bool big;
  const _CheckIcon({required this.on, this.big = false});

  @override
  Widget build(BuildContext context) {
    final s = big ? 24.0 : 20.0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: s,
      height: s,
      decoration: BoxDecoration(
        color: on ? AppColors.primary : AppColors.surface,
        shape: BoxShape.circle,
        border: Border.all(color: on ? AppColors.primary : AppColors.border, width: 1.5),
      ),
      child: Icon(Icons.check_rounded, size: s * 0.65, color: on ? Colors.white : AppColors.border),
    );
  }
}

class _ProcessingOverlay extends StatelessWidget {
  final _Step step;
  const _ProcessingOverlay({required this.step});

  @override
  Widget build(BuildContext context) {
    final (title, sub) = switch (step) {
      _Step.prepare => ('결제를 준비하고 있어요', '주문 정보를 확인하는 중'),
      _Step.pg => ('결제를 진행하고 있어요', '결제창에서 인증을 완료해주세요'),
      _Step.confirm => ('결제를 승인하고 있어요', '잠시만 기다려주세요'),
    };
    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0x991E2430),
        child: Center(
          child: Container(
            width: 260,
            padding: const EdgeInsets.fromLTRB(20, 26, 20, 22),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(22)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.primary)),
                const SizedBox(height: 18),
                Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
                const SizedBox(height: 4),
                Text(sub, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.mid)),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: _Step.values.map((s) {
                    final done = s.index <= step.index;
                    return Container(
                      width: 26,
                      height: 4,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(color: done ? AppColors.primary : AppColors.border, borderRadius: BorderRadius.circular(2)),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── 결제 완료 ───────────────────────────────────
/// 1인 회비 — 모자라지 않게 100원 단위로 올림. 1명 이하이거나 인원을 모르면 null
int? perPersonDues(int amount, int? headcount) {
  if (headcount == null || headcount < 2 || amount <= 0) return null;
  return ((amount / headcount) / 100).ceil() * 100;
}

/// 결제 완료 후 단톡방에 붙여 넣는 회비 안내 문구
String duesNotice(CheckoutOrder order, int amount) {
  final each = perPersonDues(amount, order.headcount);
  return [
    '[${order.title}] 예약 완료!',
    if (order.optionName != null) '· 상품: ${order.optionName}',
    if (order.hostName != null) '· 업체: ${order.hostName}',
    if (order.schedule != null) '· 일정: ${order.schedule}',
    '· 총액: ₩${formatWon(amount)}${order.headcount != null ? ' (${order.headcount}명)' : ''}',
    if (each != null) '→ 1인 ₩${formatWon(each)}씩 보내 주세요',
    '(SPACE HUB로 예약했어요)',
  ].join('\n');
}

class _SuccessView extends StatelessWidget {
  final PaymentReceipt receipt;
  final CheckoutOrder order;
  const _SuccessView({super.key, required this.receipt, required this.order});

  String _dt(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}.${two(d.month)}.${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    // 결제 완료 — 체크 표시 근처에서 색종이와 짧은 진동 (수락과 함께 가장 기쁜 순간)
    return ConfettiBurst(origin: const Alignment(0, -0.62), child: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 48, 20, 20),
              children: [
                Center(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 520),
                    curve: Curves.elasticOut,
                    builder: (_, v, child) => Transform.scale(scale: v, child: child),
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        color: AppColors.green,
                        shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: AppColors.green.a30, blurRadius: 24, offset: const Offset(0, 8))],
                      ),
                      child: const Icon(Icons.check_rounded, size: 48, color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                const Center(child: Text('결제가 완료됐어요', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5))),
                const SizedBox(height: 6),
                Center(
                  child: Text(order.hostName != null ? '${order.hostName}님께 예약이 전달됐어요' : '예약이 확정됐어요',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: AppColors.mid)),
                ),
                const SizedBox(height: 10),
                Center(
                  child: Text('₩${formatWon(receipt.amount)}',
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppColors.primary, letterSpacing: -0.5)),
                ),
                const SizedBox(height: 26),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: AppStyles.card(radius: 20),
                  child: Column(
                    children: [
                      // 긴 제목의 끝 글자만 다음 줄로 떨어지지 않게("찾아/요") 단어 단위로 줄바꿈
                      _row('상품', keepWords(order.optionName == null ? order.title : '${order.title}\n${order.optionName}')),
                      if (order.schedule != null) _row('일정', order.schedule!),
                      _row('결제 수단', receipt.methodDetail == null ? receipt.method.label : '${receipt.method.label}\n${receipt.methodDetail}'),
                      _row('결제 일시', _dt(receipt.approvedAt)),
                      _row('주문번호', receipt.paymentId, last: true),
                    ],
                  ),
                ),
                // 총무가 결제한 뒤 바로 하는 일 = 단톡방에 회비 공지 — 붙여 넣을 문구를 만들어 준다
                if (perPersonDues(receipt.amount, order.headcount) case final each?) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
                    decoration: BoxDecoration(color: AppColors.primary.a08, borderRadius: BorderRadius.circular(16)),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${order.headcount}명이 나누면', style: AppTextStyles.caption),
                              const SizedBox(height: 2),
                              Text('1인 ₩${formatWon(each)}',
                                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.3)),
                            ],
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: duesNotice(order, receipt.amount)));
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                              content: Text('회비 안내를 복사했어요. 단톡방에 붙여 넣어 보세요'),
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: AppColors.primary,
                              duration: Duration(seconds: 2),
                            ));
                          },
                          style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: AppColors.primary),
                          icon: const Icon(Icons.content_copy_rounded, size: 18),
                          label: const Text('회비 안내 복사', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Center(
                  child: Text(keepWords('예약 내역은 마이 > 예약 내역에서 언제든 볼 수 있어요'), textAlign: TextAlign.center, style: AppTextStyles.caption),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(receipt),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: const Text('확인', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white)),
              ),
            ),
          ),
        ],
      ),
    ));
  }

  Widget _row(String label, String value, {bool last = false}) => Padding(
        padding: EdgeInsets.only(bottom: last ? 0 : 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 고정 폭(72)이면 큰 글씨에서 "결제 수/단"으로 끊겼다 — 라벨은 한 줄로 필요한 만큼, 값이 나머지
            Text(label, maxLines: 1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: AppColors.mid)),
            const SizedBox(width: 16),
            Expanded(
              child: Text(value,
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark, height: 1.45)),
            ),
          ],
        ),
      );
}
