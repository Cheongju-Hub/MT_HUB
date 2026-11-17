import 'package:clock/clock.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../core/korean_text.dart';
import '../widgets/common.dart';
import '../models/models.dart';
import '../models/reverse_data.dart';
import '../services/api_service.dart';

// ════════════════════════════════════════════════
// 카테고리 선택 시트 — 요청을 어느 카테고리로 올릴지 하나만 고른다
// ════════════════════════════════════════════════
Future<String?> showCategoryPickerSheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36, height: 4,
                decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 18),
            const Text('어떤 제안을 받아볼까요?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
            const SizedBox(height: 4),
            const Text('한 번에 한 가지 카테고리만 요청할 수 있어요', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: AppColors.mid)),
            const SizedBox(height: 14),
            ...kCategories.map((c) => _CatPickRow(meta: c, onTap: () => Navigator.pop(ctx, c.name))),
          ],
        ),
      ),
      ),
    ),
  );
}

class _CatPickRow extends StatelessWidget {
  final CatMeta meta;
  final VoidCallback onTap;
  const _CatPickRow({required this.meta, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(color: meta.tint, borderRadius: BorderRadius.circular(14)),
              child: Icon(meta.icon, color: meta.color, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(meta.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
                  const SizedBox(height: 2),
                  Text(meta.tagline, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.mid)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.light),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════
// 조건 올리기 — 카테고리마다 다른 항목을 보여준다
// ════════════════════════════════════════════════
class NeedsFormPage extends StatefulWidget {
  final String category;
  final Map<String, dynamic>? prefill; // AI픽에서 넘어온 조건
  final void Function(Map<String, String> newQuote) onSuccess;
  const NeedsFormPage({super.key, required this.category, required this.onSuccess, this.prefill});

  @override
  State<NeedsFormPage> createState() => _NeedsFormPageState();
}

class _NeedsFormPageState extends State<NeedsFormPage> {
  late final CatMeta _meta = catMeta(widget.category);

  // "추가로 전할 말" 예시 — 전에는 모든 카테고리에 펜션 문구(늦은 체크아웃)가 나왔다
  String get _noteHint => switch (widget.category) {
        '식당' => '예) 알레르기 있는 사람이 2명 있어요',
        '전세버스' => '예) 중간에 휴게소 한 번 들러 주세요',
        '워크숍' => '예) 팀빌딩 게임 위주로 진행해 주세요',
        '파티룸' => '예) 케이크 반입이 가능했으면 좋겠어요',
        _ => '예) 늦은 체크아웃이면 좋아요',
      };

  late final List<NeedField> _fields = needSpec(widget.category);
  late final Map<String, GlobalKey> _fieldKeys = {for (final f in _fields) f.key: GlobalKey()}; // 빠진 칸으로 스크롤할 때 쓴다
  final Map<String, dynamic> _v = {};
  final Map<String, TextEditingController> _tc = {};
  // 출발지 → 도착지처럼 글 칸이 이어지면 키보드의 "다음"으로 바로 넘어간다 (전에는 키보드만 닫혔다)
  late final Map<String, FocusNode> _fn = {for (final f in _fields) if (f.type == NeedType.text) f.key: FocusNode()};
  final _noteCtrl = TextEditingController();
  bool _showValidation = false;
  bool _submitting = false;
  String _baseline = ''; // 처음 값 — 달라졌을 때만 나갈 때 임시저장을 묻는다
  bool _resumedDraft = false; // 임시저장을 이어 쓴 글이면 등록 후 지운다
  PriceStats? _stats; // 서버 시세 (Mock은 샘플) — 없으면 표시하지 않는다

  static const _toggleTag = {'bbq': '바비큐', 'room': '단독 룸', 'alcohol': '주류 가능'};

  @override
  void initState() {
    super.initState();
    ApiService.fetchPriceStats(widget.category).then((s) { if (mounted) setState(() => _stats = s); }).catchError((_) {});
    for (final f in _fields) {
      switch (f.type) {
        case NeedType.date:
          _v[f.key] = null;
          break;
        case NeedType.text:
          _tc[f.key] = TextEditingController();
          break;
        case NeedType.slider:
          _v[f.key] = f.initial;
          break;
        case NeedType.single:
          _v[f.key] = f.options[_clampInt(f.initial, 0, f.options.length - 1)];
          break;
        case NeedType.multi:
          _v[f.key] = <String>[];
          break;
        case NeedType.toggle:
          _v[f.key] = false;
          break;
      }
    }
    final pre = widget.prefill;
    if (pre != null) _apply(pre);
    _baseline = _draftJson();
    if (pre == null) _offerDraft();
  }

  void _apply(Map<String, dynamic> pre) {
    // AI 픽에서 손님이 적은 원문 — 조건표보다 생생해서 사장님이 보기 좋다 ("추가로 전할 말"로)
    if (pre['_note'] is String && _noteCtrl.text.isEmpty) _noteCtrl.text = pre['_note'] as String;
    {
      for (final f in _fields) {
        if (!pre.containsKey(f.key)) continue;
        final val = pre[f.key];
        switch (f.type) {
          case NeedType.date:
            // 지난 날짜(지난주에 임시저장한 글 등)는 버린다 — 그대로 두면 서버가 "시작 날짜는 오늘 이후"로 막고, 날짜 고르기도 열리지 않았다
            final d = val is DateTime ? val : val is String ? DateTime.tryParse(val) : null;
            if (d != null && !_isPast(d)) _v[f.key] = d;
            break;
          case NeedType.text:
            if (val is String) _tc[f.key]!.text = val;
            break;
          case NeedType.slider:
            if (val is int) _v[f.key] = _snap(f, val);
            break;
          case NeedType.single:
            if (val is String && f.options.contains(val)) _v[f.key] = val;
            break;
          case NeedType.multi:
            if (val is List) {
              _v[f.key] = val.whereType<String>().where((o) => f.options.contains(o)).toList();
            }
            break;
          case NeedType.toggle:
            if (val is bool) _v[f.key] = val;
            break;
        }
      }
    }
  }

  // ── 임시저장 ─ 서버에는 글 하나만 저장되고, 항목별 값은 내용(content)에 JSON으로 넣는다
  Map<String, dynamic> _draftValues() => {
    for (final f in _fields)
      f.key: switch (f.type) {
        NeedType.date => (_v[f.key] as DateTime?)?.toIso8601String(),
        NeedType.text => _tc[f.key]!.text,
        _ => _v[f.key],
      },
    '_note': _noteCtrl.text,
  };

  String _draftJson() => jsonEncode(_draftValues());

  Future<void> _offerDraft() async {
    final draft = await ApiService.fetchDraft();
    if (!mounted || draft == null || draft['category'] != ApiService.categoryCode(widget.category)) return;
    Object? values;
    try {
      values = jsonDecode(draft['content'] as String? ?? '');
    } catch (_) {
      return;
    }
    if (values is! Map<String, dynamic>) return;
    final resume = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('작성하던 요청이 있어요', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        content: const Text('임시저장한 내용을 이어서 작성할까요?', style: TextStyle(fontSize: 13, color: AppColors.mid)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('새로 작성', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('이어서 작성', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w900))),
        ],
      ),
    );
    if (!mounted) return;
    if (resume == true) {
      final saved = values;
      setState(() {
        _apply(saved);
        _noteCtrl.text = saved['_note'] as String? ?? '';
        _resumedDraft = true;
      });
      _baseline = _draftJson();
    } else if (resume == false) {
      ApiService.deleteDraft().catchError((_) {});
    }
  }

  Future<bool> _saveDraft() {
    final date = _v['date'] as DateTime?;
    final iso = date?.toIso8601String().split('T').first;
    final endIso = date == null ? null : _endOf(date).toIso8601String().split('T').first;
    return ApiService.saveDraft({
      'title': '$_people명 ${widget.category} 찾아요',
      'content': _draftJson(),
      'region': _v['region'] is String ? _v['region'] as String : '',
      'startDate': ?iso,
      'endDate': ?endIso,
      'headcount': _people,
      'budget': _budgetTotalMan * 10000,
      'category': ?ApiService.categoryCode(widget.category),
    });
  }

  /// 나가기 — 고친 내용이 있으면 임시저장할지 묻는다. 바깥을 누르면 계속 작성
  Future<void> _leave() async {
    if (_submitting) return;
    final navigator = Navigator.of(context);
    if (_draftJson() == _baseline) {
      navigator.pop();
      return;
    }
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('작성 중인 내용이 있어요', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        content: const Text('임시저장하면 다음에 이어서 쓸 수 있어요.', style: TextStyle(fontSize: 13, color: AppColors.mid)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('저장 안 함', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('임시저장', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w900))),
        ],
      ),
    );
    if (save == null || !mounted) return;
    if (save && !await _saveDraft()) {
      if (mounted) _warn('임시저장하지 못했어요. 다시 시도해주세요');
      return;
    }
    if (mounted) navigator.pop();
  }

  @override
  void dispose() {
    for (final c in _tc.values) {
      c.dispose();
    }
    for (final n in _fn.values) {
      n.dispose();
    }
    _noteCtrl.dispose();
    super.dispose();
  }

  int _clampInt(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

  int _snap(NeedField f, int v) {
    final c = _clampInt(v, f.min, f.max);
    final steps = ((c - f.min) / f.step).round();
    return _clampInt(f.min + steps * f.step, f.min, f.max);
  }

  String _fmtDate(DateTime d) {
    const w = ['월', '화', '수', '목', '금', '토', '일'];
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}.$m.$day (${w[d.weekday - 1]})';
  }

  static bool _isPast(DateTime d) {
    final now = clock.now();
    return DateTime(d.year, d.month, d.day).isBefore(DateTime(now.year, now.month, now.day));
  }

  Future<void> _pickDate() async {
    final now = clock.now();
    final current = _v['date'] as DateTime?;
    final picked = await showDatePicker(
      context: context,
      initialDate: current != null && !_isPast(current) ? current : now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) setState(() => _v['date'] = picked);
  }

  void _warn(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w700)),
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.orange,
      duration: const Duration(seconds: 2),
    ));
  }

  int get _people => (_v['people'] as int?) ?? 1;

  /// 고른 일정의 숙박 수 — '2박', '1박 2일', '3박 이상'에서 앞 숫자, 당일은 0
  int get _nights {
    for (final key in ['nights', 'stay', 'time']) {
      final v = _v[key];
      if (v is! String) continue;
      final m = RegExp(r'(\d)박').firstMatch(v);
      if (m != null) return int.parse(m.group(1)!);
    }
    return 0;
  }

  DateTime _endOf(DateTime start) => start.add(Duration(days: _nights));

  NeedField get _budgetField => _fields.firstWhere((f) => f.key == 'budget');

  /// 시세와 같은 단위의 예산(원) — 식당은 1인, 나머지는 입력한 총액 그대로
  int get _budgetUnitWon => ((_v['budget'] as int?) ?? 0) * 10000;

  /// 예산 총액(만원) — 1인 기준이면 인원수를 곱한다
  int get _budgetTotalMan {
    final b = (_v['budget'] as int?) ?? 0;
    return _budgetField.perPerson ? b * _people : b;
  }

  /// 빠진 칸이 화면 밖에 있으면 안내만 떠서 손님이 직접 찾아야 했다 — 그 칸으로 스크롤한다
  void _scrollToField(NeedField f) {
    final ctx = _fieldKeys[f.key]?.currentContext;
    if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300), alignment: 0.1);
  }

  Future<void> _submit() async {
    if (_submitting) return;
    for (final f in _fields) {
      if (f.type == NeedType.date && _v[f.key] is DateTime && _isPast(_v[f.key] as DateTime)) _v[f.key] = null; // 작성 중에 날짜가 지났으면 다시 고르게
      if (f.type == NeedType.date && _v[f.key] == null) {
        setState(() => _showValidation = true);
        _scrollToField(f);
        _warn('${withObjectParticle(f.label)} 선택해주세요');
        return;
      }
      if (f.type == NeedType.text && _tc[f.key]!.text.trim().isEmpty) {
        setState(() => _showValidation = true);
        _scrollToField(f);
        _warn('${withObjectParticle(f.label)} 입력해주세요');
        return;
      }
    }

    final date = _v['date'] as DateTime;
    final tags = <String>['$_people명'];
    final lines = <String>[];

    for (final f in _fields) {
      switch (f.type) {
        case NeedType.date:
          lines.add('${f.label}: ${_fmtDate(date)}');
          break;
        case NeedType.text:
          lines.add('${f.label}: ${_tc[f.key]!.text.trim()}');
          break;
        case NeedType.slider:
          if (f.key == 'budget') {
            final suffix = f.perPerson ? ' (1인 ${_v[f.key]}만원, 총 $_budgetTotalMan만원)' : '';
            lines.add('${f.label}: ${f.hint ?? ''} ${_v[f.key]}만원 이하$suffix'.replaceAll('  ', ' '));
          } else {
            lines.add('${f.label}: ${_v[f.key]}${f.unit}');
          }
          break;
        case NeedType.single:
          final s = _v[f.key] as String;
          lines.add('${f.label}: $s');
          if (f.key != 'region' && f.key != 'time' && f.key != 'start') tags.add(s);
          break;
        case NeedType.multi:
          final picked = (_v[f.key] as List).cast<String>();
          if (picked.isNotEmpty) {
            lines.add('${f.label}: ${picked.join(', ')}');
            tags.addAll(picked);
          }
          break;
        case NeedType.toggle:
          if (_v[f.key] == true) {
            lines.add(f.label);
            final t = _toggleTag[f.key];
            if (t != null) tags.insert(1, t);
          }
          break;
      }
    }
    final note = _noteCtrl.text.trim();
    if (note.isNotEmpty) lines.add('추가 요청: $note');

    // 지역 — 버스는 출발지 → 도착지
    String region = '청주';
    if (widget.category == '전세버스') {
      region = '${_tc['from']!.text.trim()} → ${_tc['to']!.text.trim()}';
    } else if (_v['region'] is String) {
      region = _v['region'] as String;
    }

    final title = widget.category == '전세버스'
        ? '$region $_people명 전세버스'
        : '$_people명 ${widget.category} 찾아요';
    final budgetWon = (_budgetTotalMan * 10000).toString();
    final iso = date.toIso8601String().split('T').first;
    final end = _endOf(date);
    final endIso = end.toIso8601String().split('T').first;
    final detail = lines.join('\n');

    setState(() => _submitting = true);
    String? serverPostId; // 서버가 준 진짜 ID — 목록에 넣을 때 써야 상세·마감·수정이 동작한다
    try {
      if (!ApiService.isMockMode) {
        final created = await ApiService.createPost({
        'title': title,
        'cat': widget.category,
        'region': region,
        'headcount': '$_people',
        'budget': budgetWon,
        'startDateIso': iso,
        'endDateIso': endIso,
        'detail': detail,
      });
        serverPostId = created.id;
      }
    } catch (e) {
      // 시간 초과는 서버엔 저장됐을 수 있다 — 실패로 보고 다시 누르면 같은 요청이 두 번 올라가 사장님들이 두 번 봤다.
      // 내 요청에서 방금 쓴 글(제목·내용 같음)을 찾으면 성공으로 이어 간다
      if (e is ApiException && e.message.startsWith('서버 응답이 늦어지고')) {
        try {
          final mine = await ApiService.fetchMyPosts();
          serverPostId = mine.where((p) => p.title == title && p.detail == detail && p.isOpen).firstOrNull?.id;
        } catch (_) {}
      }
      if (serverPostId == null) {
        // 서버에 저장되지 않았으면 성공 처리하지 않는다 (내 화면에만 보이는 글이 생기지 않게)
        if (!mounted) return;
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('요청 등록에 실패했어요. ${ApiService.errorMessage(e)}'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.orange,
        ));
        return;
      }
    }
    if (_resumedDraft) ApiService.deleteDraft().catchError((_) {});
    if (!mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    widget.onSuccess({
      'title': title,
      'catName': widget.category,
      'region': region,
      'headcount': '$_people',
      'budget': budgetWon,
      'schedule': _nights == 0 ? _fmtDate(date) : '${_fmtDate(date)} — ${_fmtDate(end)}',
      'detail': detail,
      'tags': tags.take(8).join(','),
      'postId': ?serverPostId,
    });
  }

  // ── 위젯 조각 ───────────────────────────────
  Widget _section({required String label, String? hint, Widget? trailing, required Widget child}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
              if (hint != null) ...[
                const SizedBox(width: 8),
                Text(hint, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.light)),
              ],
              const Spacer(),
              ?trailing,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  /// 슬라이더 옆 한 칸 이동 버튼 (끝값이면 흐리게)
  Widget _stepButton(IconData icon, String label, VoidCallback? onTap) {
    final on = onTap != null;
    return Semantics(
      button: true,
      enabled: on,
      label: label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: on ? _meta.color.a12 : AppColors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: on ? _meta.color : AppColors.border, width: 1.5),
              ),
              child: Icon(icon, size: 18, color: on ? _meta.color : AppColors.light),
            ),
          ),
        ),
      ),
    );
  }

  Widget _chip(String label, bool on, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: on ? _meta.color : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: on ? _meta.color : AppColors.border, width: 1.5),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 13, fontWeight: on ? FontWeight.w900 : FontWeight.w700, color: on ? Colors.white : AppColors.dark),
        ),
      ),
    );
  }

  Widget _buildField(NeedField f) {
    switch (f.type) {
      case NeedType.date:
        final d = _v[f.key] as DateTime?;
        final error = _showValidation && d == null;
        return _section(
          label: f.label,
          child: GestureDetector(
            onTap: _pickDate,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: error ? AppColors.orange : AppColors.border, width: 1.5),
              ),
              child: Row(
                children: [
                  Icon(Icons.event_rounded, size: 20, color: d == null ? AppColors.light : _meta.color),
                  const SizedBox(width: 10),
                  Text(
                    d == null ? '날짜를 선택해주세요' : _fmtDate(d),
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: d == null ? AppColors.light : AppColors.dark),
                  ),
                ],
              ),
            ),
          ),
        );

      case NeedType.text:
        final empty = _showValidation && _tc[f.key]!.text.trim().isEmpty;
        final textKeys = _fn.keys.toList();
        final i = textKeys.indexOf(f.key);
        final nextKey = i + 1 < textKeys.length ? textKeys[i + 1] : null;
        return _section(
          label: f.label,
          child: TextField(
            controller: _tc[f.key],
            focusNode: _fn[f.key],
            textInputAction: nextKey != null ? TextInputAction.next : TextInputAction.done,
            onSubmitted: nextKey != null ? (_) => _fn[nextKey]!.requestFocus() : null,
            onChanged: (_) {
              if (_showValidation) setState(() {});
            },
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.dark),
            decoration: InputDecoration(
              hintText: f.hint,
              hintStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: AppColors.light),
              filled: true,
              fillColor: AppColors.surface,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: empty ? AppColors.orange : AppColors.border, width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: _meta.color, width: 2),
              ),
            ),
          ),
        );

      case NeedType.slider:
        final val = (_v[f.key] as int?) ?? f.initial;
        final isBudget = f.key == 'budget';
        final valueText = isBudget ? '$val${f.unit} 이하' : '$val${f.unit}';
        return _section(
          label: f.label,
          hint: f.hint,
          trailing: Text(valueText, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _meta.color, letterSpacing: -0.5)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 슬라이더만으로는 "32명"처럼 정확한 값을 맞추기 어려워 양옆에 한 칸씩 움직이는 −/+ 버튼
              Row(
                children: [
                  _stepButton(Icons.remove_rounded, '${f.label} 줄이기', val > f.min ? () => setState(() => _v[f.key] = _snap(f, val - f.step)) : null),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: _meta.color,
                        thumbColor: _meta.color,
                        overlayColor: _meta.color.a12,
                        inactiveTrackColor: AppColors.border,
                      ),
                      child: Slider(
                        value: val.toDouble(),
                        min: f.min.toDouble(),
                        max: f.max.toDouble(),
                        divisions: (f.max - f.min) ~/ f.step,
                        onChanged: (d) => setState(() => _v[f.key] = _snap(f, d.round())),
                      ),
                    ),
                  ),
                  _stepButton(Icons.add_rounded, '${f.label} 늘리기', val < f.max ? () => setState(() => _v[f.key] = _snap(f, val + f.step)) : null),
                ],
              ),
              if (isBudget && f.perPerson)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Text('$_people명 기준 총 $_budgetTotalMan만원 이하',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
                ),
            ],
          ),
        );

      case NeedType.single:
        return _section(
          label: f.label,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: f.options.map((o) => _chip(o, _v[f.key] == o, () => setState(() => _v[f.key] = o))).toList(),
          ),
        );

      case NeedType.multi:
        final picked = (_v[f.key] as List).cast<String>();
        return _section(
          label: f.label,
          hint: '여러 개 선택',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: f.options.map((o) {
              final on = picked.contains(o);
              return _chip(o, on, () {
                setState(() {
                  final next = List<String>.from(picked);
                  if (on) {
                    next.remove(o);
                  } else {
                    next.add(o);
                  }
                  _v[f.key] = next;
                });
              });
            }).toList(),
          ),
        );

      case NeedType.toggle:
        final on = _v[f.key] == true;
        return Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Row(
            children: [
              Expanded(child: Text(f.label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark))),
              Switch(
                value: on,
                activeTrackColor: _meta.color,
                onChanged: (b) => setState(() => _v[f.key] = b),
              ),
            ],
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;
    // 펜션·전세버스는 인원이 많으면 객실·차량을 여러 개 써서 "옵션 1개 평균"과 단위가 다르다 → 이 인원·일정의 예상 총액
    final start = (_v['date'] as DateTime?) ?? clock.now();
    final group = const {'펜션', '전세버스'}.contains(widget.category)
        ? groupPriceEstimate(widget.category, kServices, _people, start, _endOf(start))
        : null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) { if (!didPop) _leave(); },
      child: Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                // 요청서는 길지 않다 — 화면 밖 칸도 만들어 두어야 빠진 칸으로 스크롤할 수 있다
                // ignore: deprecated_member_use — 새 scrollCacheExtent는 3.41 이후에만 있어 팀원의 이전 Flutter에서도 빌드되게 둔다
                cacheExtent: 4000,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
  tooltip: '뒤로',
                      padding: EdgeInsets.zero,
                      alignment: Alignment.centerLeft,
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: AppColors.dark),
                      onPressed: _leave,
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 40, height: 40,
                        decoration: BoxDecoration(color: _meta.tint, borderRadius: BorderRadius.circular(12)),
                        child: Icon(_meta.icon, color: _meta.color, size: 22),
                      ),
                      const SizedBox(width: 10),
                      Text(_meta.name, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: _meta.color)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(keepWords('조건을 고르면\n사장님들이 가격을 제안해요'),
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppColors.dark, height: 1.25, letterSpacing: -1)),
                  const SizedBox(height: 28),
                  ..._fields.map((f) => KeyedSubtree(key: _fieldKeys[f.key], child: _buildField(f))),
                  _section(
                    label: '추가로 전할 말',
                    hint: '선택',
                    child: TextField(
                      controller: _noteCtrl,
                      maxLines: 3,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: AppColors.dark),
                      decoration: InputDecoration(
                        hintText: _noteHint, // 카테고리마다 다른 예시
                        hintStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: AppColors.light),
                        filled: true,
                        fillColor: AppColors.surface,
                        contentPadding: const EdgeInsets.all(16),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: AppColors.border, width: 1.5),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: _meta.color, width: 2),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: AppColors.border, width: 1.5)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 예산은 사장님이 가격을 정하는 기준인데 요청서 아래쪽이라, 처음 쓰는 손님은 기본값(100만원)을 못 보고 보냈다.
                  // 보내기 버튼 위에 늘 보이게 하고, 누르면 예산 칸으로 간다
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _scrollToField(_budgetField),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          const Text('내 예산', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              _budgetField.perPerson ? '1인 ${_v['budget']}만원 · 총 $_budgetTotalMan만원 이하' : '$_budgetTotalMan만원 이하',
                              maxLines: 2, overflow: TextOverflow.ellipsis, // 큰 글씨에서 "총 90만원 …"으로 총액이 잘렸다

                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.dark),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text('바꾸기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _meta.color)),
                        ],
                      ),
                    ),
                  ),
                  if (group != null) ...[
                    Row(
                      children: [
                        const Text('예상 금액', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
                        const SizedBox(width: 8),
                        Text('약 ${won((group.median / 10000).round() * 10000)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.dark)),
                        const SizedBox(width: 6),
                        Flexible(child: Text(
                          '$_people명${widget.category == '펜션' ? ' · ${_nights < 1 ? 1 : _nights}박' : ''} · 등록된 ${group.services}곳 기준',
                          maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w400, color: AppColors.light),
                        )),
                      ],
                    ),
                    // 예산 총액이 예상 금액의 70%도 안 되면 미리 알린다 — 올리고 나서 제안이 안 와 실망하지 않게
                    if (_budgetTotalMan > 0 && _budgetTotalMan * 10000 * 10 < group.median * 7) ...[
                      const SizedBox(height: 4),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(keepWords('예산이 이 인원·일정의 예상 금액보다 많이 낮아 제안이 적을 수 있어요'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.orange)),
                      ),
                    ],
                    const SizedBox(height: 10),
                  ] else if (stats != null) ...[
                    Row(
                      children: [
                        const Text('평균 시세', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
                        const SizedBox(width: 8),
                        // 평균이라 원 단위까지 보이면 어색하다 — 천 원 단위로 반올림
                        Text('약 ${won((stats.avg / 1000).round() * 1000)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.dark)),
                        const SizedBox(width: 6),
                        Flexible(child: Text(stats.unitLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w400, color: AppColors.light))),
                      ],
                    ),
                    // 예산(식당은 1인, 나머지는 총액)이 평균의 70%도 안 되면 미리 알린다 — 올리고 나서 제안이 안 와 실망하지 않게.
                    // 여러 날·여러 객실이면 총액이 평균보다 커야 정상이라, 이 경우에도 낮다는 판단은 맞다
                    // 파티룸(시간 대관)·워크숍(반나절)은 시세가 1일 기준이라 짧게 빌리는 예산과 비교하면 늘 낮게 나와 뺀다
                    if (const {'펜션', '식당', '전세버스'}.contains(widget.category) && _budgetUnitWon > 0 && _budgetUnitWon * 10 < stats.avg * 7) ...[
                      const SizedBox(height: 4),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(keepWords('예산이 평균 시세보다 많이 낮아 제안이 적을 수 있어요'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.orange)),
                      ),
                    ],
                    const SizedBox(height: 10),
                  ],
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _submitting ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _meta.color,
                        disabledBackgroundColor: _meta.color.a50,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      child: _submitting
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                          : const Text('사장님들께 제안 요청하기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
