import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../services/api_service.dart';

/// 견적 작성·수정 시트 — [quoteId]가 있으면 수정, 없으면 [postId]에 새로 제출한다. 저장했으면 true
Future<bool> showQuoteSheet(BuildContext context, {String? postId, String? quoteId, int? price, String? description}) async {
  assert(postId != null || quoteId != null);
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _QuoteSheet(postId: postId, quoteId: quoteId, price: price, description: description),
  );
  return saved ?? false;
}

class _QuoteSheet extends StatefulWidget {
  final String? postId;
  final String? quoteId;
  final int? price;
  final String? description;
  const _QuoteSheet({this.postId, this.quoteId, this.price, this.description});

  @override
  State<_QuoteSheet> createState() => _QuoteSheetState();
}

class _QuoteSheetState extends State<_QuoteSheet> {
  late final _price = TextEditingController(text: widget.price?.toString() ?? '');
  late final _description = TextEditingController(text: widget.description ?? '');
  bool _submitting = false;
  String? _error;

  bool get _editing => widget.quoteId != null;

  @override
  void dispose() {
    _price.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final price = int.tryParse(_price.text.replaceAll(RegExp(r'[^\d]'), ''));
    final description = _description.text.trim();
    if (price == null || price <= 0) {
      setState(() => _error = '견적 금액을 올바르게 입력해주세요');
      return;
    }
    if (description.isEmpty) {
      setState(() => _error = '견적 설명을 입력해주세요');
      return;
    }
    setState(() { _submitting = true; _error = null; });
    try {
      if (_editing) {
        await ApiService.updateQuote(quoteId: widget.quoteId!, price: price, description: description);
      } else {
        await ApiService.createQuote(postId: widget.postId!, price: price, description: description);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = ApiService.errorMessage(e, fallback: _editing ? '견적을 수정하지 못했어요. 다시 시도해주세요' : '견적 제출에 실패했어요. 다시 시도해주세요');
      });
    }
  }

  InputDecoration _deco(String hint, {String? suffix, EdgeInsets? padding}) => InputDecoration(
    hintText: hint,
    suffixText: suffix,
    filled: true,
    fillColor: AppColors.bg,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
    contentPadding: padding ?? const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 20),
              Text(_editing ? '견적 수정하기' : '견적 제출하기', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
              const SizedBox(height: 4),
              Text(
                _editing ? '게스트가 수락하기 전까지 고칠 수 있어요.' : '제출과 동시에 게스트와의 채팅방이 열려요.',
                style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 18),
              const Text('견적 금액', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
              const SizedBox(height: 8),
              TextField(controller: _price, keyboardType: TextInputType.number, decoration: _deco('예: 350000', suffix: '원')),
              const SizedBox(height: 14),
              const Text('견적 설명', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
              const SizedBox(height: 8),
              TextField(controller: _description, maxLines: 4, decoration: _deco('포함 내역, 일정, 특이사항 등을 적어주세요', padding: const EdgeInsets.all(14))),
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
      ),
    );
  }
}
