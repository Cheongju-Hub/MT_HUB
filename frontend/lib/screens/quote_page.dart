import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../services/api_service.dart';

class QuotePage extends StatefulWidget {
  final VoidCallback? onBack;
  final void Function(Map<String, String> newQuote)? onSuccess; // ✅ 새 견적 데이터 전달
  const QuotePage({super.key, this.onBack, this.onSuccess});

  @override
  State<QuotePage> createState() => _QuotePageState();
}

class _QuotePageState extends State<QuotePage> {
  int currentStep = 0;
  String selectedGridCat = '숙소';
  double budgetValue = 5000000;
  bool isSubmitted = false;
  bool _showValidation = false; // ✅ 유효성 실패 시 필드 강조

  // ✅ 실제 입력 컨트롤러
  final _titleCtrl = TextEditingController(text: '');
  final _detailCtrl = TextEditingController(text: '');
  late final _headcountCtrl = TextEditingController(text: '$_headcount');
  String _selectedRegion = '강원도';
  int _headcount = 30;
  DateTime? _startDate;
  DateTime? _endDate;

  static const _regions = ['강원도', '경기도', '충청도', '전라도', '경상도', '제주도'];

  @override
  void initState() {
    super.initState();
    _loadDraft();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _detailCtrl.dispose();
    _headcountCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadDraft() async {
    final draft = await ApiService.fetchDraft();
    if (draft == null || !mounted) return;
    setState(() {
      _titleCtrl.text = draft['title'] as String? ?? '';
      _detailCtrl.text = draft['content'] as String? ?? '';
      selectedGridCat = draft['category'] as String? ?? selectedGridCat;
      _selectedRegion = draft['region'] as String? ?? _selectedRegion;
      final hc = draft['headcount'] as int?;
      if (hc != null) { _headcount = hc; _headcountCtrl.text = '$hc'; }
      final b = draft['budget'] as int?;
      if (b != null) budgetValue = b.toDouble();
      final sd = draft['startDate'] as String?;
      final ed = draft['endDate'] as String?;
      if (sd != null) _startDate = DateTime.tryParse(sd);
      if (ed != null) _endDate = DateTime.tryParse(ed);
    });
  }

  Future<void> _saveDraft() async {
    final ok = await ApiService.saveDraft({
      'title': _titleCtrl.text.trim(),
      'content': _detailCtrl.text.trim(),
      'region': _selectedRegion,
      'category': selectedGridCat,
      'headcount': _headcount,
      'budget': budgetValue.toInt(),
      if (_startDate != null) 'startDate': _startDate!.toIso8601String().split('T').first,
      if (_endDate != null) 'endDate': _endDate!.toIso8601String().split('T').first,
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? '임시저장 완료! 나중에 이어서 작성할 수 있어요 📝' : '임시저장에 실패했어요. 다시 시도해주세요'),
      behavior: SnackBarBehavior.floating,
      backgroundColor: ok ? AppColors.primary : AppColors.orange,
      duration: const Duration(seconds: 2),
    ));
  }

  String get _formattedStart => _startDate == null ? '날짜 선택' : '${_startDate!.year}.${_startDate!.month.toString().padLeft(2,'0')}.${_startDate!.day.toString().padLeft(2,'0')}';
  String _catEmoji(String cat) {
    const map = {'숙소': '🏠 숙소', '버스': '🚌 버스', '장비': '🎤 장비', '케이터링': '🍖 케이터링', '액티비티': '🎮 액티비티', '포토': '📸 포토'};
    return map[cat] ?? '📋 $cat';
  }
  String get _formattedEnd => _endDate == null ? '날짜 선택' : '${_endDate!.year}.${_endDate!.month.toString().padLeft(2,'0')}.${_endDate!.day.toString().padLeft(2,'0')}';
  int get _nights => (_startDate != null && _endDate != null) ? _endDate!.difference(_startDate!).inDays.clamp(0, 99) : 0;

  final Map<String, bool> tagsState = {
    '바베큐 가능': true,
    '수영장': true,
    '노래방': false,
    '취사 가능': false,
    '주차장': false,
    '반려동물 가능': false,
    '단독 사용': false,
  };

  @override
  Widget build(BuildContext context) {
    if (isSubmitted) return _buildSuccessView();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        // step0이고 아무것도 안 입력했으면 즉시 뒤로
        final hasInput = currentStep > 0 || _titleCtrl.text.isNotEmpty;
        if (!hasInput) { widget.onBack?.call(); return; }
        final leave = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text('작성 중단', style: TextStyle(fontWeight: FontWeight.w900)),
            content: const Text('작성 중인 내용이 사라져요.\n정말 나가시겠어요?', style: TextStyle(fontSize: 13, color: AppColors.mid)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('계속 작성', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800))),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('나가기', style: TextStyle(color: AppColors.mid))),
            ],
          ),
        ) ?? false;
        if (leave && context.mounted) widget.onBack?.call();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: Container(
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.border))),
            child: AppBar(
              backgroundColor: AppColors.surface,
              elevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.chevron_left, color: AppColors.mid),
                onPressed: () {
                  if (currentStep > 0) {
                    setState(() => currentStep--);
                  } else {
                    widget.onBack?.call();
                  }
                },
              ),
              title: const Text('견적 요청하기', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark)),
              centerTitle: true,
              actions: [
                GestureDetector(
                  onTap: _saveDraft,
                  child: const Padding(
                    padding: EdgeInsets.only(right: 18),
                    child: Center(
                      child: Text('임시저장', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        body: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              color: AppColors.surface,
              child: Row(
                children: [
                  _buildStepCircle(0, '카테고리'),
                  _buildStepLine(0),
                  _buildStepCircle(1, '조건 입력'),
                  _buildStepLine(1),
                  _buildStepCircle(2, '확인 및 제출'),
                ],
              ),
            ),
            Container(height: 1, color: AppColors.border),
            Expanded(
              child: GestureDetector(
                onTap: () => FocusScope.of(context).unfocus(),
                behavior: HitTestBehavior.translucent,
                child: ListView(
                  padding: const EdgeInsets.all(18),
                  physics: const BouncingScrollPhysics(),
                  children: [
                    if (currentStep == 0) _buildStep0Content(),
                    if (currentStep == 1) _buildStep1Content(),
                    if (currentStep == 2) _buildStep2Content(),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: () async {
                        // 0. 새 카테고리에 대응이 없는 옛 카테고리(장비/액티비티/포토 등)는 첫 단계에서 바로 안내
                        if (currentStep == 0 && !ApiService.isSupportedCategory(selectedGridCat)) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(ApiService.unsupportedCategoryMessage(selectedGridCat)),
                            behavior: SnackBarBehavior.floating,
                            backgroundColor: AppColors.orange,
                            duration: const Duration(seconds: 3),
                          ));
                          return;
                        }

                        // 1. 검증 로직 (1단계일 경우)
                        if (currentStep == 1) {
                          if (_titleCtrl.text.trim().isEmpty || _startDate == null || _endDate == null) {
                            setState(() => _showValidation = true);
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(_titleCtrl.text.trim().isEmpty ? '게시글 제목을 입력해주세요!' : 'MT 일정을 선택해주세요!'),
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: AppColors.orange,
                              duration: const Duration(seconds: 2),
                            ));
                            return; // 검증 실패 시 여기서 종료
                          }
                        }

                        // 2. 검증 통과 후 로직 (Dead Code 해결 지점)
                        setState(() => _showValidation = false);
                        
                        if (currentStep < 2) {
                          setState(() => currentStep++);
                        } else {
                          // ✅ ApiService.createPost 실연동 — 백엔드는 ISO(yyyy-MM-dd) 날짜 필요
                          // 실패하면 사용자에게 알리고 여기서 멈춘다 (서버에 없는 글이 내 화면에만 보이지 않게, 임시저장도 지우지 않음)
                          try {
                            await ApiService.createPost({
                            'title': _titleCtrl.text.trim(),
                            'cat': selectedGridCat,
                            'region': _selectedRegion,
                            'headcount': '$_headcount',
                            'budget': budgetValue.toInt().toString(),
                            'startDate': _formattedStart,
                            'endDate': _formattedEnd,
                            if (_startDate != null) 'startDateIso': _startDate!.toIso8601String().split('T').first,
                            if (_endDate != null) 'endDateIso': _endDate!.toIso8601String().split('T').first,
                            'detail': _detailCtrl.text.trim(),
                          });
                          } catch (e) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text('게시글 등록에 실패했어요. ${ApiService.errorMessage(e)}'),
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: AppColors.orange,
                              duration: const Duration(seconds: 3),
                            ));
                            return;
                          }
                          await ApiService.deleteDraft();
                          if (mounted) setState(() => isSubmitted = true);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        minimumSize: const Size.fromHeight(50),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        elevation: 0,
                      ),
                      child: Text(
                        currentStep == 2 ? '게시글 등록하기' : '다음 단계로',
                        style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _saveDraft,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                        side: const BorderSide(color: AppColors.border, width: 1.5),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('임시저장', style: TextStyle(color: AppColors.mid, fontSize: 14, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep0Content() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildFormLabel('서비스 카테고리'),
        _buildCategoryGrid(),
      ],
    );
  }

  Widget _buildStep1Content() {
    final budgetFormatted = (budgetValue.toInt()).toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ✅ Step0에서 선택한 카테고리 — 읽기전용 표시 (재선택 불가, 뒤로가기로 변경)
        _buildFormLabel('선택한 카테고리', isReq: false),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: AppColors.primary3,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.primary.withAlpha(102), width: 1.5),
          ),
          child: Row(
            children: [
              const Icon(Icons.check_circle_rounded, size: 16, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(selectedGridCat, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.primary)),
              const Spacer(),
              GestureDetector(
                onTap: () => setState(() => currentStep = 0),
                child: const Text('변경하기', style: TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w700, decoration: TextDecoration.underline)),
              ),
            ],
          ),
        ),

        // 제목 — 실제 TextField
        _buildFormLabel('게시글 제목'),
        _buildRealTextField(_titleCtrl, '예) 강원도 숙소 구합니다 — 30명, 2박 3일',
            isError: _showValidation && _titleCtrl.text.trim().isEmpty, autofocus: true),

        // 지역 — 칩 그리드 (이모지 없이 깔끔하게)
        _buildFormLabel('지역'),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 2.8,
            children: _regions.map((r) {
              final isSelected = _selectedRegion == r;
              return GestureDetector(
                onTap: () => setState(() => _selectedRegion = r),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primary : AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: isSelected ? AppColors.primary : AppColors.border, width: 1.5),
                  ),
                  child: Center(
                    child: Text(
                      r,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: isSelected ? Colors.white : AppColors.mid),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),

        // 일정 — 날짜 범위 선택
        _buildFormLabel('MT 일정'),
        GestureDetector(
          onTap: () async {
            final range = await showDateRangePicker(
              context: context,
              firstDate: DateTime.now(),
              lastDate: DateTime.now().add(const Duration(days: 365)),
              initialDateRange: (_startDate != null && _endDate != null)
                  ? DateTimeRange(start: _startDate!, end: _endDate!)
                  : null,
              helpText: 'MT 일정 선택',
              saveText: '선택',
              builder: (ctx, child) => Theme(
                data: Theme.of(ctx).copyWith(
                  colorScheme: const ColorScheme.light(
                    primary: AppColors.primary,
                    onPrimary: Colors.white,
                    surface: Colors.white,
                    onSurface: AppColors.dark,
                  ),
                  textButtonTheme: TextButtonThemeData(
                    style: TextButton.styleFrom(foregroundColor: AppColors.primary),
                  ),
                ),
                child: child!,
              ),
            );
            if (range != null) {
              setState(() {
                _startDate = range.start;
                _endDate = range.end;
              });
            }
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: (_startDate != null && _endDate != null) ? AppColors.primary3 : AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: (_showValidation && (_startDate == null || _endDate == null))
                    ? AppColors.orange
                    : (_startDate != null && _endDate != null)
                        ? AppColors.primary
                        : AppColors.border,
                width: (_startDate != null) ? 2 : 1.5,
              ),
            ),
            child: (_startDate != null && _endDate != null)
                ? Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('시작일', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.primary)),
                            const SizedBox(height: 3),
                            Text(_formattedStart, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
                          ],
                        ),
                      ),
                      Container(
                        width: 28, height: 28,
                        decoration: BoxDecoration(color: AppColors.primary.withAlpha(38), borderRadius: BorderRadius.circular(8)),
                        child: const Icon(Icons.arrow_forward_rounded, size: 14, color: AppColors.primary),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text('종료일', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.primary)),
                            const SizedBox(height: 3),
                            Text(_formattedEnd, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
                          ],
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Icon(Icons.date_range_rounded, size: 20,
                        color: (_showValidation && _startDate == null) ? AppColors.orange : AppColors.light),
                      const SizedBox(width: 10),
                      Text(
                        '시작일 → 종료일 선택',
                        style: TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600,
                          color: (_showValidation && _startDate == null) ? AppColors.orange : AppColors.light,
                        ),
                      ),
                      const Spacer(),
                      const Icon(Icons.chevron_right, size: 18, color: AppColors.light),
                    ],
                  ),
          ),
        ),
        if (_nights > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(10)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.check_circle_rounded, size: 14, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Text('$_nights박 ${_nights + 1}일  ·  $_formattedStart ~ $_formattedEnd',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
                ],
              ),
            ),
          ),
        const SizedBox(height: 10),

        // 인원 — +/- 스테퍼 + 빠른 선택
        _buildFormLabel('인원 수'),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border, width: 1.5),
          ),
          child: Column(
            children: [
              // 스테퍼 행
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  GestureDetector(
                    onTap: () { setState(() => _headcount = (_headcount - 5).clamp(5, 500)); _headcountCtrl.text = '$_headcount'; },
                    child: Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border, width: 1.5)),
                      child: const Icon(Icons.remove, size: 18, color: AppColors.mid),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 120,
                    child: TextField(
                      controller: _headcountCtrl,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.primary),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                        suffixText: '명',
                        suffixStyle: TextStyle(fontSize: 14, color: AppColors.mid, fontWeight: FontWeight.w600),
                        isDense: true,
                      ),
                      onChanged: (v) { final n = int.tryParse(v); if (n != null && n >= 5 && n <= 500) setState(() => _headcount = n); },
                      onEditingComplete: () {
                        final n = int.tryParse(_headcountCtrl.text);
                        if (n == null || n < 5) { setState(() { _headcount = 5; _headcountCtrl.text = '5'; }); }
                        else if (n > 500) { setState(() { _headcount = 500; _headcountCtrl.text = '500'; }); }
                        FocusScope.of(context).unfocus();
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: () { setState(() => _headcount = (_headcount + 5).clamp(5, 500)); _headcountCtrl.text = '$_headcount'; },
                    child: Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.primary, width: 1.5)),
                      child: const Icon(Icons.add, size: 18, color: AppColors.primary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // 빠른 선택 칩
              Row(
                children: [
                  const Text('빠른 선택', style: TextStyle(fontSize: 10, color: AppColors.light, fontWeight: FontWeight.w600)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Row(
                      children: [20, 30, 50, 100].map((n) => Expanded(
                        child: GestureDetector(
                          onTap: () { setState(() => _headcount = n); _headcountCtrl.text = '$n'; },
                          child: Container(
                            margin: const EdgeInsets.only(left: 6),
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            decoration: BoxDecoration(
                              color: _headcount == n ? AppColors.primary3 : AppColors.bg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _headcount == n ? AppColors.primary : AppColors.border, width: 1.5),
                            ),
                            child: Center(
                              child: Text('$n명', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _headcount == n ? AppColors.primary : AppColors.mid)),
                            ),
                          ),
                        ),
                      )).toList(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('5~500명 · 직접 입력 또는 5명 단위 조정', style: TextStyle(fontSize: 10, color: AppColors.light, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 예산
        _buildFormLabel('예산'),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    budgetValue == 0 ? '제한 없음' : '₩$budgetFormatted',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.primary),
                  ),
                  if (budgetValue > 0)
                    const Padding(
                      padding: EdgeInsets.only(left: 6, top: 2),
                      child: Text('이하', style: TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
                    ),
                ],
              ),
              Slider(
                value: budgetValue,
                min: 0, max: 20000000, divisions: 40,
                onChanged: (val) => setState(() => budgetValue = val),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: const [
                  Text('제한 없음', style: TextStyle(fontSize: 9, color: AppColors.light, fontWeight: FontWeight.w600)),
                  Text('500만', style: TextStyle(fontSize: 9, color: AppColors.light, fontWeight: FontWeight.w600)),
                  Text('1,000만', style: TextStyle(fontSize: 9, color: AppColors.light, fontWeight: FontWeight.w600)),
                  Text('2,000만+', style: TextStyle(fontSize: 9, color: AppColors.light, fontWeight: FontWeight.w600)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 시설 태그
        _buildFormLabel('원하는 시설 / 조건', isReq: false),
        Wrap(
          spacing: 6, runSpacing: 6,
          children: tagsState.keys.map((tag) => GestureDetector(
            onTap: () => setState(() => tagsState[tag] = !tagsState[tag]!),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: tagsState[tag]! ? AppColors.primary3 : AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: tagsState[tag]! ? AppColors.primary : AppColors.border, width: 1.5),
              ),
              child: Text(tag, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: tagsState[tag]! ? AppColors.primary : AppColors.mid)),
            ),
          )).toList(),
        ),
        const SizedBox(height: 6),
        const Text('원하는 조건을 선택하면 호스트에게 전달됩니다', style: TextStyle(fontSize: 10, color: AppColors.light, fontWeight: FontWeight.w600)),
        const SizedBox(height: 14),

        // 상세 내용 — 실제 TextField
        _buildFormLabel('상세 내용', isReq: false),
        Container(
          decoration: BoxDecoration(color: AppColors.surface, border: Border.all(color: AppColors.border, width: 1.5), borderRadius: BorderRadius.circular(12)),
          child: TextField(
            controller: _detailCtrl,
            maxLines: 4,
            maxLength: 500,
            style: const TextStyle(fontSize: 13, color: AppColors.dark, height: 1.6),
            decoration: const InputDecoration(
              hintText: '요청 사항을 자유롭게 작성해주세요\n예) 바베큐 필수, 독채 펜션 선호...',
              hintStyle: TextStyle(fontSize: 13, color: AppColors.light),
              border: InputBorder.none,
              contentPadding: EdgeInsets.all(13),
              counterStyle: TextStyle(fontSize: 10, color: AppColors.light),
            ),
            onChanged: (_) => setState(() {}), // ✅ maxLength counter 갱신 (rebuild 비용 미미)
          ),
        ),
      ],
    );
  }

  Widget _buildStep2Content() {
    final budgetMan = (budgetValue / 10000).round();
    final title = _titleCtrl.text.isEmpty ? '(제목 미입력)' : _titleCtrl.text;
    final schedule = _nights > 0 ? '$_formattedStart — $_formattedEnd ($_nights박)' : '(일정 미선택)';
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('요청 내용 요약', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.light, letterSpacing: 0.5)),
              const SizedBox(height: 10),
              _buildSummaryRow('카테고리', selectedGridCat),
              _buildSummaryRow('제목', title),
              _buildSummaryRow('지역', _selectedRegion),
              _buildSummaryRow('일정', schedule),
              _buildSummaryRow('인원', '$_headcount명'),
              _buildSummaryRow('예산', '$budgetMan만원 이하'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.blue3,
            border: Border.all(color: AppColors.blue2, width: 1.5),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info, color: AppColors.blue, size: 16),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  '게시글이 등록되면 조건에 맞는 호스트들이 견적을 보내드립니다. 평균 2시간 이내에 첫 견적을 받을 수 있어요.',
                  style: TextStyle(color: AppColors.blueDeep, fontSize: 11, fontWeight: FontWeight.w600, height: 1.6),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSuccessView() {
    final budgetMan = (budgetValue / 10000).round(); // ✅ _buildStep2Content와 동일 계산
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.chevron_left, color: AppColors.mid),
          onPressed: () {
            setState(() { isSubmitted = false; currentStep = 0; });
            widget.onBack?.call(); // ✅ 홈/탐색으로 완전 복귀
          },
        ),
        title: const Text('등록 완료', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark)),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 40),
        children: [
          Center(
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(color: AppColors.green3, borderRadius: BorderRadius.circular(24)),
              child: const Icon(Icons.check_circle, size: 40, color: AppColors.green),
            ),
          ),
          const SizedBox(height: 20),
          const Text('게시글 등록 완료!', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.dark)),
          const SizedBox(height: 8),
          const Text('호스트들이 견적을 검토 중이에요.\n평균 2시간 이내에 첫 견적이 도착해요!', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: AppColors.mid, fontWeight: FontWeight.w600, height: 1.7)),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border, width: 1.5),
            ),
            child: Column(
              children: [
                _buildSummaryRow('카테고리', selectedGridCat, divider: true),
                _buildSummaryRow('지역', _selectedRegion, divider: true),
                _buildSummaryRow('일정', _nights > 0 ? '$_formattedStart — $_formattedEnd' : '(미선택)', divider: true),
                _buildSummaryRow('인원', '$_headcount명', divider: true),
                _buildSummaryRow('예산', '$budgetMan만원 이하', divider: true),
                _buildSummaryRow('시설/조건',
                  () { final sel = tagsState.entries.where((e) => e.value).map((e) => e.key).join(' · '); return sel.isNotEmpty ? sel : '없음'; }(),
                  divider: false),
              ],
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () {
              // ✅ 새 견적 항목 데이터 생성해서 콜백으로 전달
              final newQuote = {
                'title': _titleCtrl.text.isNotEmpty ? _titleCtrl.text : '$selectedGridCat 견적 요청',
                'cat': _catEmoji(selectedGridCat),
                'date': DateTime.now().toString().substring(0, 10).replaceAll('-', '.'),
                'status': '모집중',
                'bids': '0',
                'budget': budgetValue == 0 ? '제한 없음' : '${(budgetValue / 10000).round()}만원',
                'region': _selectedRegion,
                'headcount': '$_headcount',
                'schedule': _nights > 0 ? '$_formattedStart — $_formattedEnd ($_nights박)' : '미정',
                'detail': _detailCtrl.text,
                'tags': tagsState.entries.where((e) => e.value).map((e) => e.key).join(','),
              };
              if (widget.onSuccess != null) {
                // ✅ QuotePage 자체의 context로 직접 pop → 확실하게 닫힘
                Navigator.of(context).pop();
                widget.onSuccess!(newQuote); // 탭 이동 + 게시글/마이페이지 등록
              } else {
                Navigator.of(context).pop();
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              elevation: 0,
            ),
            child: const Text('견적 페이지로 이동 ↗', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  Widget _buildStepCircle(int step, String title) {
    bool isDone = currentStep >= step;
    bool isCurrent = currentStep == step;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: isDone ? AppColors.primary : AppColors.surface,
            shape: BoxShape.circle,
            border: Border.all(color: isDone ? AppColors.primary : AppColors.light, width: 1.5),
          ),
          alignment: Alignment.center,
          child: isDone && !isCurrent
              ? const Icon(Icons.check, size: 12, color: Colors.white)
              : Text((step + 1).toString(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: isDone ? Colors.white : AppColors.light)),
        ),
        const SizedBox(width: 6),
        Text(title, style: TextStyle(fontSize: 11, fontWeight: isDone ? FontWeight.w800 : FontWeight.w600, color: isDone ? AppColors.dark : AppColors.light)),
      ],
    );
  }

  Widget _buildStepLine(int step) {
    bool isDone = currentStep > step;
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8),
        height: 2,
        color: isDone ? AppColors.primary : AppColors.border,
      ),
    );
  }
  Widget _buildFormLabel(String label, {bool isReq = true}) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Row(
        children: [
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
          if (isReq) const Text(' *', style: TextStyle(color: AppColors.orange, fontSize: 12, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildCategoryGrid() {
    final cats = [
      {'e': '🏠', 't': '숙소'},
      {'e': '🚌', 't': '버스'},
      {'e': '🎤', 't': '장비'},
      {'e': '🍖', 't': '케이터링'},
      {'e': '🎮', 't': '액티비티'},
      {'e': '📸', 't': '포토'},
    ];
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 1.4,
      children: cats.map((c) {
        bool isSel = selectedGridCat == c['t'];
        return GestureDetector(
          onTap: () => setState(() => selectedGridCat = c['t']!),
          child: Container(
            decoration: BoxDecoration(
              color: isSel ? AppColors.primary3 : AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: isSel ? AppColors.primary : AppColors.border, width: 1.5),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(c['e']!, style: const TextStyle(fontSize: 18)),
                const SizedBox(height: 3),
                Text(c['t']!, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: isSel ? AppColors.primary : AppColors.mid)),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildRealTextField(TextEditingController ctrl, String hint, {bool isError = false, bool autofocus = false}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: isError ? AppColors.errorBg : AppColors.surface,
        border: Border.all(color: isError ? AppColors.orange : AppColors.border, width: isError ? 2 : 1.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: TextField(
        controller: ctrl,
        autofocus: autofocus,
        style: const TextStyle(fontSize: 13, color: AppColors.dark),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(fontSize: 13, color: AppColors.light),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
        ),
        onChanged: (_) { if (_showValidation) setState(() => _showValidation = false); },
      ),
    );
  }

  Widget _buildSummaryRow(String key, String val, {bool divider = false}) {
    return Container(
      padding: EdgeInsets.symmetric(vertical: divider ? 8.0 : 4.0),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: divider ? AppColors.border : Colors.transparent, width: divider ? 1 : 0)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(key, style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
          Text(val, style: const TextStyle(fontSize: 12, color: AppColors.dark, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════
// 공통 유틸 위젯
// ════════════════════════════════════════════════

/// ✅ 반복 펄스 애니메이션 (매칭 로딩용)
