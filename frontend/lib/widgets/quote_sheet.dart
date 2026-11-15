import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/reverse_data.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../core/korean_text.dart';
import 'common.dart';

/// 견적 작성·수정 시트 — [quoteId]가 있으면 수정, 없으면 [postId]에 새로 제출한다. 저장했으면 true
/// [postId]를 주면(수정일 때도) 손님 요청의 인원·예산·일정을 함께 보여 주고, 금액을 예산과 비교해 준다.
Future<bool> showQuoteSheet(BuildContext context, {String? postId, String? quoteId, int? price, String? description}) async {
  assert(postId != null || quoteId != null);
  final pending = PendingSave();
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _QuoteSheet(postId: postId, quoteId: quoteId, price: price, description: description, pending: pending),
  );
  return pending.result(saved);
}

class _QuoteSheet extends StatefulWidget {
  final String? postId;
  final String? quoteId;
  final int? price;
  final String? description;
  final PendingSave pending;
  const _QuoteSheet({this.postId, this.quoteId, this.price, this.description, required this.pending});

  @override
  State<_QuoteSheet> createState() => _QuoteSheetState();
}

class _QuoteSheetState extends State<_QuoteSheet> {
  late final _price = TextEditingController(text: widget.price == null ? '' : formatWon(widget.price!));
  late final _description = TextEditingController(text: widget.description ?? '');
  // 금액 칸에서 키보드 "다음"을 누르면 사이의 예산 칩을 건너뛰고 설명 칸으로 간다
  final _descriptionFocus = FocusNode();
  bool _submitting = false;
  String? _error;

  bool get _editing => widget.quoteId != null;

  /// 견적을 낼 손님 요청 (목록에 없으면 요약 없이 금액만 받는다)
  late final PostData? _post = widget.postId == null ? null : kPosts.where((p) => p.id == widget.postId).firstOrNull;
  int get _budget => _post == null ? 0 : parseWon(_post.budget);

  /// 다른 사장님들의 제안 금액 — 요청 상세에서 이미 보이는 정보라, 금액을 정하는 이 시트에도 보여 준다
  /// (전에는 예산만 보여서 최저 제안보다 비싼 견적을 모르고 보내기 쉬웠다)
  List<int> get _otherPrices {
    final me = UserSession.instance.userId;
    return [
      for (final b in _post?.bids ?? const <BidItem>[])
        if (b.id != widget.quoteId && (me == null || b.hostId != me) && parseWon(b.price) > 0) parseWon(b.price),
    ];
  }
  int get _people => _post == null ? 0 : int.tryParse(_post.count.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
  int? get _priceValue => digitsOf(_price.text);

  @override
  void initState() {
    super.initState();
    _price.addListener(_refresh);
  }

  // 금액을 고치면 "금액을 올바르게…" 안내를 거둔다 (전에는 올바른 금액을 넣어도 제출 전까지 빨간 안내가 남았다, Q288)
  void _refresh() => setState(() {
        if (_error == _priceError && (_priceValue ?? 0) > 0) _error = null;
      });

  static const _priceError = '견적 금액을 올바르게 입력해주세요';
  static const _descriptionError = '견적 설명을 입력해주세요';

  @override
  void dispose() {
    _price.removeListener(_refresh);
    _price.dispose();
    _description.dispose();
    _descriptionFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final price = _priceValue;
    // 기본 문구의 "포함 내역:"을 비워 둔 채 보내면 손님에게 빈 항목이 그대로 보였다 — 빈 항목 줄은 빼고 보낸다 (Q288)
    final description = _description.text.split('\n').where((l) => l.trim() != '포함 내역:').join('\n').trim();
    if (price == null || price <= 0) {
      setState(() => _error = _priceError);
      return;
    }
    if (description.isEmpty) {
      setState(() => _error = _descriptionError);
      return;
    }
    setState(() { _submitting = true; _error = null; });
    try {
      final save = _editing
          ? ApiService.updateQuote(quoteId: widget.quoteId!, price: price, description: description)
          : ApiService.createQuote(postId: widget.postId!, price: price, description: description);
      widget.pending.future = save;
      await save;
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = ApiService.errorMessage(e, fallback: _editing ? '견적을 수정하지 못했어요. 다시 시도해주세요' : '견적 제출에 실패했어요. 다시 시도해주세요');
      });
    }
  }

  void _setPrice(int v) {
    // 만원 단위로 맞춰 손님이 읽기 쉽게
    final rounded = (v / 10000).round() * 10000;
    _price.text = formatWon(rounded);
    _price.selection = TextSelection.collapsed(offset: _price.text.length);
  }

  /// 빈 설명에 넣는 기본 문구 — 손님이 비교할 때 보는 항목(포함 내역·추가 요금)을 빠뜨리지 않게
  void _fillTemplate() {
    final people = _people > 0 ? '$_people명 기준 ' : '';
    _description.text = '$people견적이에요.\n포함 내역: \n추가 요금: 없음\n문의는 채팅으로 편하게 주세요.';
    if (_error == _descriptionError) _error = null;
    _description.selection = TextSelection.collapsed(offset: _description.text.indexOf('포함 내역: ') + '포함 내역: '.length);
  }

  InputDecoration _deco(String hint, {String? suffix, EdgeInsets? padding}) => InputDecoration(
    hintText: hint,
    suffixText: suffix,
    filled: true,
    fillColor: AppColors.bg,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
    contentPadding: padding ?? const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  );

  Widget _chip(String label, VoidCallback onTap) => ActionChip(
    label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
    onPressed: onTap,
    backgroundColor: AppColors.primary3,
    side: BorderSide.none,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    visualDensity: VisualDensity.compact,
  );

  /// 손님이 올린 조건 한 줄 요약
  Widget _postSummary(PostData p) {
    final schedule = scheduleLabel(p.schedule);
    final facts = [p.count, if (_budget > 0) '예산 ${p.budget}', schedule, p.loc].where((s) => s.isNotEmpty).toList();
    const factStyle = TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600, height: 1.4);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
          const SizedBox(height: 4),
          // 항목 단위로 줄을 넘긴다 (한 덩어리 글이면 "충북 보/은"처럼 글자 중간에서 끊겼다)
          Wrap(children: [
            // 구분점은 앞 항목 끝에 붙인다 (줄 머리에 "· 충북 보은"처럼 점이 오지 않게)
            for (var i = 0; i < facts.length; i++) Text(i == facts.length - 1 ? facts[i] : '${facts[i]} · ', style: factStyle),
          ]),
          if (_otherPrices case final others when others.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '다른 사장님 견적 ${others.length}개 · 지금 최저 ₩${formatWon(others.reduce((a, b) => a < b ? a : b))}',
              style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w800, height: 1.4),
            ),
          ],
          // 견적은 서비스와 묶이지 않아 펜션 사장님도 식당 요청에 보낼 수 있다 — 막지는 않고, 종류가 다르다는 것만 알린다 (Q315)
          if (!_editing)
            if (ApiService.myServiceCategories() case final mine when mine.isNotEmpty && p.cat.isNotEmpty && !mine.contains(p.cat)) ...[
              const SizedBox(height: 6),
              Text(
                keepWords('${p.cat} 요청이에요. 내 서비스(${mine.join('·')})와 종류가 달라요 — 맞출 수 있을 때만 보내 주세요'),
                style: const TextStyle(fontSize: 12, color: AppColors.orange, fontWeight: FontWeight.w700, height: 1.4),
              ),
            ],
        ],
      ),
    );
  }

  /// 예산의 30% 이하이거나 5배 이상 — 자릿수를 잘못 넣었을 가능성이 크다
  bool _suspicious(int v) => _budget > 0 && (v * 10 <= _budget * 3 || v >= _budget * 5);

  /// 입력한 금액 풀이 — 콤마 금액, 1인당, 예산 대비
  Widget? _priceHint() {
    final v = _priceValue;
    if (v == null || v <= 0) return null;
    final parts = <InlineSpan>[TextSpan(text: '₩${formatWon(v)}', style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.dark))];
    // 손님이 보는 제안 카드와 같은 표기(1인 약 ₩26,700, 백 원 단위) — 전에는 여기만 "1인 26,667원"이었다 (Q289)
    if (_people > 0) parts.add(TextSpan(text: keepWords(' · 1인 약 ₩${formatWon(((v / _people) / 100).round() * 100)}')));
    if (_budget > 0) {
      final diff = ((v - _budget) * 100 / _budget).round();
      parts.add(TextSpan(
        // 낱말 중간("낮/아요")에서 줄이 바뀌지 않게 (통합테스트 I-21)
        text: keepWords(diff < 0 ? ' · 예산보다 ${-diff}% 낮아요' : diff == 0 ? ' · 예산에 딱 맞아요' : ' · 예산보다 $diff% 높아요'),
        style: TextStyle(fontWeight: FontWeight.w800, color: diff <= 0 && !_suspicious(v) ? AppColors.green : AppColors.orange),
      ));
    }
    final line = Text.rich(TextSpan(children: parts), style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600));
    // 자릿수 실수 — 150만원 예산에 300000(0 하나 빠짐)을 넣으면 "예산보다 80% 낮아요 · 가장 싼 제안" 초록 칭찬만 보였다
    final typo = !_suspicious(v)
        ? null
        : v * 10 <= _budget * 3
            ? '예산의 ${(v * 100 / _budget).round()}%예요 · 금액의 0 개수를 다시 확인해 주세요'
            : v >= _budget * 5
                ? '예산의 ${(v / _budget).toStringAsFixed(0)}배예요 · 금액의 0 개수를 다시 확인해 주세요'
                : null;
    if (typo != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line,
          const SizedBox(height: 2),
          Text(keepWords(typo), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.orange)),
        ],
      );
    }
    // 경쟁 상황 — 예산보다 10% 낮아도 다른 사장님 최저보다 비쌀 수 있다(운영 서버 시연: 108만원 vs 최저 80만원인데 초록 "낮아요"만 보였다)
    final others = _otherPrices;
    if (others.isEmpty) return line;
    final low = others.reduce((a, b) => a < b ? a : b);
    final gap = v - low;
    final versus = gap < 0
        ? '지금 최저보다 ₩${formatWon(-gap)} 낮아요 · 가장 싼 견적이 돼요'
        : gap == 0
            ? '지금 최저 견적과 같은 금액이에요'
            : '지금 최저(₩${formatWon(low)})보다 ₩${formatWon(gap)} 높아요 · 설명에 차이를 적어 주세요';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        line,
        const SizedBox(height: 2),
        Text(keepWords(versus), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: gap <= 0 ? AppColors.green : AppColors.orange)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final hint = _priceHint();
    // 보내는 중에는 뒤로가기·바깥 누르기로 닫히지 않게
    return PopScope(canPop: !_submitting, child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        // 작은 폰·큰 글씨에서도 취소·제출 버튼은 늘 보이게 스크롤 밖 아래에 둔다
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 20),
              Text(_editing ? '견적 수정하기' : '견적 제출하기', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
              const SizedBox(height: 4),
              Text(
                _editing ? '손님이 수락하기 전까지 고칠 수 있어요.' : '제출과 동시에 손님과의 채팅방이 열려요.',
                style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600),
              ),
              if (_post != null) ...[
                const SizedBox(height: 14),
                _postSummary(_post),
              ],
              const SizedBox(height: 18),
              const Text('견적 금액', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
              const SizedBox(height: 8),
              TextField(controller: _price, keyboardType: TextInputType.number, inputFormatters: const [NumberInputFormatter.won], textInputAction: TextInputAction.next, onSubmitted: (_) => _descriptionFocus.requestFocus(), decoration: _deco(_budget > 0 ? '예: ${formatWon(_budget)}' : '예: 350,000', suffix: '원')),
              if (hint != null) ...[
                const SizedBox(height: 6),
                hint,
              ],
              if (_budget > 0) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  // 다른 제안이 예산보다 한참 낮으면 예산 칩(-10%까지)은 다 최저보다 비싸다
                  // (운영 시연: 예산 120만·최저 80만 → 칩 120/114/108만 모두 지는 금액) → 최저 기준 칩을 앞에
                  if (_otherPrices case final others when others.isNotEmpty)
                    _chip('최저보다 5% 낮게', () => _setPrice((others.reduce((a, b) => a < b ? a : b) * 0.95).round())),
                  _chip('예산 그대로', () => _setPrice(_budget)),
                  _chip('예산 -5%', () => _setPrice((_budget * 0.95).round())),
                  _chip('예산 -10%', () => _setPrice((_budget * 0.9).round())),
                ]),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  const Expanded(child: Text('견적 설명', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark))),
                  if (_description.text.trim().isEmpty)
                    GestureDetector(
                      onTap: () => setState(_fillTemplate),
                      child: const Text('기본 문구 넣기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _description, maxLines: 4,
                focusNode: _descriptionFocus,
                onChanged: (v) => setState(() { if (_error == _descriptionError && v.trim().isNotEmpty) _error = null; }), // 비었을 때만 "기본 문구 넣기"를 보인다
                decoration: _deco(keepWords('포함 내역, 일정, 특이사항 등을 적어주세요'), padding: const EdgeInsets.all(14)),
              ),
            ],
            ))),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.orange, fontWeight: FontWeight.w700)),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), side: const BorderSide(color: AppColors.border, width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                      child: const Text('취소', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _submitting ? null : _submit,
                      style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: AppColors.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 0),
                      child: _submitting
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                          : Text(_editing ? '수정하기' : '제출하기', style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    ));
  }
}
