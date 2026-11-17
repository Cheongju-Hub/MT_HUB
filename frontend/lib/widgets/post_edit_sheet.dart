import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import 'common.dart';

/// 내 요청글 수정 — 서버의 원본 값을 받아 채우고, 전부 다시 보낸다. 저장했으면 true
Future<bool> showPostEditSheet(BuildContext context, PostData post) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _PostEditSheet(post: post),
  );
  return saved ?? false;
}

class _PostEditSheet extends StatefulWidget {
  final PostData post;
  const _PostEditSheet({required this.post});

  @override
  State<_PostEditSheet> createState() => _PostEditSheetState();
}

class _PostEditSheetState extends State<_PostEditSheet> {
  final _title = TextEditingController();
  final _content = TextEditingController();
  final _region = TextEditingController();
  final _headcount = TextEditingController();
  final _budget = TextEditingController(); // 만원 단위로 입력
  PostEditData? _original;
  DateTimeRange? _range;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _region.dispose();
    _headcount.dispose();
    _budget.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await ApiService.fetchPostForEdit(widget.post.id);
      if (!mounted) return;
      setState(() {
        _original = d;
        _title.text = d.title;
        _content.text = d.content;
        _region.text = d.region;
        _headcount.text = '${d.headcount ?? ''}';
        _budget.text = (d.budget ?? 0) > 0 ? '${d.budget! ~/ 10000}' : '';
        _range = d.startDate != null && d.endDate != null ? DateTimeRange(start: d.startDate!, end: d.endDate!) : null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = ApiService.errorMessage(e, fallback: '요청글을 불러오지 못했어요'));
    }
  }

  Future<void> _pickDates() async {
    final now = clock.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = _range;
    final range = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      initialDateRange: current != null && !current.start.isBefore(today) ? current : null,
    );
    if (range != null && mounted) setState(() => _range = range);
  }

  Future<void> _save() async {
    final original = _original;
    if (original == null) return;
    final headcount = int.tryParse(_headcount.text.trim());
    final budget = int.tryParse(_budget.text.trim().isEmpty ? '0' : _budget.text.trim());
    if (_title.text.trim().isEmpty) {
      setState(() => _error = '제목을 입력해주세요');
      return;
    }
    if (headcount == null || headcount < 1) {
      setState(() => _error = '인원을 1명 이상으로 입력해주세요');
      return;
    }
    if (budget == null || budget < 0) {
      setState(() => _error = '예산을 숫자로 입력해주세요');
      return;
    }
    // 시작일이 지난 모집 중 요청은 제목만 고쳐도 서버가 "시작 날짜는 오늘 이후"로 막았다 — 무엇을 할지 먼저 알린다
    final today = DateUtils.dateOnly(clock.now());
    if (_range != null && DateUtils.dateOnly(_range!.start).isBefore(today)) {
      setState(() => _error = '시작일이 지났어요. 일정을 다시 골라 주세요');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      await ApiService.updatePost(widget.post.id, PostEditData(
        title: _title.text.trim(),
        content: _content.text.trim(),
        region: _region.text.trim(),
        startDate: _range?.start,
        endDate: _range?.end,
        headcount: headcount,
        budget: budget * 10000,
        category: original.category,
      ));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = ApiService.errorMessage(e, fallback: '저장하지 못했어요. 다시 시도해주세요');
        });
      }
    }
  }

  InputDecoration _deco(String hint, {String? suffix}) => InputDecoration(
    hintText: hint,
    suffixText: suffix,
    filled: true,
    fillColor: AppColors.bg,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
  );

  String _dateText(DateTime d) => '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final range = _range;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        // 작은 폰·큰 글씨에서도 취소·저장 버튼(과 오류)은 늘 보이게 스크롤 밖 아래에 둔다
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
              const Text('요청 수정', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
              // 이미 온 제안은 옛 조건 기준 — 바꾼 뒤 그 금액 그대로 수락하면 서로 오해할 수 있다
              if (widget.post.bids.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: AppColors.orangeBg, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    '이미 받은 제안 ${widget.post.bids.length}개는 바꾸기 전 조건 기준이에요. 크게 바꿨다면 채팅으로 사장님께 알려 주세요',
                    style: const TextStyle(fontSize: 12, color: AppColors.orange, fontWeight: FontWeight.w700, height: 1.4),
                  ),
                ),
              ],
              if (_original == null && _error == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_original != null) ...[
                _label('제목'),
                TextField(controller: _title, textInputAction: TextInputAction.next, maxLength: 200, decoration: _deco('요청 제목').copyWith(counterText: '')),
                _label('지역'),
                TextField(controller: _region, textInputAction: TextInputAction.next, maxLength: 100, decoration: _deco('예: 충북 청주').copyWith(counterText: '')),
                _label('일정'),
                GestureDetector(
                  onTap: _pickDates,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12)),
                    child: Row(
                      children: [
                        const Icon(Icons.date_range_rounded, size: 18, color: AppColors.mid),
                        const SizedBox(width: 10),
                        Text(
                          // 하루짜리는 날짜 하나만 (다른 화면과 같게 — 전에는 같은 날짜가 두 번 나왔다)
                          range == null ? '날짜를 선택해주세요' : DateUtils.isSameDay(range.start, range.end) ? _dateText(range.start) : '${_dateText(range.start)} — ${_dateText(range.end)}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _label('인원'),
                          TextField(controller: _headcount, textInputAction: TextInputAction.next, keyboardType: TextInputType.number, inputFormatters: const [NumberInputFormatter.people], decoration: _deco('예: 20', suffix: '명')),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _label('예산'),
                          TextField(controller: _budget, textInputAction: TextInputAction.next, keyboardType: TextInputType.number, inputFormatters: const [NumberInputFormatter(maxDigits: 5)], decoration: _deco('예: 100', suffix: '만원')),
                        ],
                      ),
                    ),
                  ],
                ),
                _label('내용'),
                TextField(controller: _content, maxLines: 4, decoration: _deco('요청 내용을 적어주세요')),
              ],
            ],
            ))),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.orange, fontWeight: FontWeight.w700)),
                if (_original == null) TextButton(onPressed: _load, child: const Text('다시 시도')),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving ? null : () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), side: const BorderSide(color: AppColors.border, width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                      child: const Text('취소', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _saving || _original == null ? null : _save,
                      style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: AppColors.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 0),
                      child: _saving
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                          : const Text('저장하기', style: TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
