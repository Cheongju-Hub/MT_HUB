import 'dart:async';
import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../core/korean_text.dart';
import '../models/models.dart';
import '../models/user_session.dart';
import '../models/reverse_data.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';
import 'service_detail_page.dart';

// ════════════════════════════════════════════════
// AI 픽 — 말하듯 적으면 조건에 맞는 호스트를 찾아준다
//  1) 조건 입력 화면 (AiPickPage)
//  2) AI 매칭 대기 화면 (_AiMatchPage) — 호스트를 골라 알림 보내기
//  3) 알림 전송 완료 화면 (_AiMatchPage 안의 sent 단계)
//  · 백엔드 연동 명세: docs/ai_pick_api.md
//  · 아래 _parse는 규칙 기반 파서예요. 정리한 조건은 요청서 미리 채우기와
//    매칭 API의 conditions로 쓰이고, 실제 추천은 백엔드(POST /ai-pick/matches)가 해요.
// ════════════════════════════════════════════════

// ── AI 픽 전용 팔레트 (보라 그라디언트 + 노란 포인트)
class _Ai {
  static const bgTop = Color(0xFF241047);
  static const bgMid = Color(0xFF3B1883);
  static const bgBottom = Color(0xFF6A32D6);
  static const glass = Color(0x14FFFFFF);
  static const glassBorder = Color(0x26FFFFFF);
  static const text = Colors.white;
  static const sub = Color(0xB3FFFFFF);
  static const faint = Color(0x73FFFFFF);
  static const yellow = Color(0xFFFFD25C);
  static const yellowTop = Color(0xFFFFE89A);
  static const yellowBottom = Color(0xFFF5A623);
  static const btnText = Color(0xFF2A1A05);
  static const pink1 = Color(0xFFF56CC0);
  static const pink2 = Color(0xFFB24DF0);

  static const background = BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [bgTop, bgMid, bgBottom],
      stops: [0, 0.55, 1],
    ),
  );
  static const iconGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [pink1, pink2],
  );
}

/// 다른 화면(홈 검색창 등)에서 AI 픽 입력칸에 문장을 넣어줄 때 사용
final aiPickDraft = ValueNotifier<String?>(null);

class AiPickPage extends StatefulWidget {
  final void Function(String category, Map<String, dynamic> prefill) onOpenNeeds;
  final VoidCallback? onBack;
  const AiPickPage({super.key, required this.onOpenNeeds, this.onBack});

  @override
  State<AiPickPage> createState() => _AiPickPageState();
}

class _Parsed {
  final String? cat;
  final Map<String, dynamic> prefill;
  final List<String> labels;
  const _Parsed(this.cat, this.prefill, this.labels);
}

class _AiPickPageState extends State<AiPickPage> with AutomaticKeepAliveClientMixin {
  static const _maxLen = 300;
  final _ctrl = TextEditingController();

  // ── 탭으로 고르기 ─────────────────────────────
  // 초창기 AI 매칭 화면의 장점: 인원·지역을 버튼으로 골라 글자를 치지 않아도 바로 시작.
  // 전시 관람객은 폰 자판으로 긴 문장을 잘 치지 않는다 → 고른 것을 문장으로 만들어 입력칸에 넣는다(고쳐 쓸 수 있음).
  static const _quickGroups = [
    ('cat', '무엇', ['펜션', '식당', '전세버스', '워크숍', '파티룸']),
    ('people', '인원', ['10명', '20명', '30명', '50명']),
    ('stay', '일정', ['당일', '1박', '2박']),
    ('region', '지역', ['청주·충북', '충남·대전', '경기', '강원']), // 요청서 지역 칸과 같은 말 (충주·제천은 요청서 지역으로 읽히지 않았다)
  ];
  final _quick = <String, String>{};
  String _lastQuick = '';

  String _quickSentence() {
    final region = _quick['region'], stay = _quick['stay'], people = _quick['people'], cat = _quick['cat'];
    if (_quick.isEmpty) return '';
    return '${region != null ? '$region에서 ' : ''}${stay != null ? '$stay, ' : ''}${people != null ? '$people이 갈 ' : ''}${cat ?? '곳'} 찾아요';
  }

  void _pickQuick(String group, String value) {
    setState(() {
      if (_quick[group] == value) {
        _quick.remove(group);
      } else {
        _quick[group] = value;
      }
      // 일정(박)은 숙소에만 — 식당에 "1박"이 붙으면 펜션으로 읽힌다
      if (_quick['cat'] != null && _quick['cat'] != '펜션') _quick.remove('stay');
      final sentence = _quickSentence();
      final cur = _ctrl.text.trim();
      if (cur.isEmpty || cur == _lastQuick) {
        _ctrl.text = sentence;
      } else if (_quick[group] != null) {
        _ctrl.text = '$cur ${_quick[group]}'; // 직접 쓴 글이 있으면 덮지 않고 뒤에 붙인다
      }
      _lastQuick = sentence;
      _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
    });
  }

  Widget _quickPicks() {
    final showStay = _quick['cat'] == null || _quick['cat'] == '펜션';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (key, label, options) in _quickGroups)
          if (key != 'stay' || showStay)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  SizedBox(width: 34, child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _Ai.sub))),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final o in options)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: _QuickChip(label: o, selected: _quick[key] == o, onTap: () => _pickQuick(key, o)),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    aiPickDraft.addListener(_onDraft);
  }

  void _onDraft() {
    final text = aiPickDraft.value;
    if (text == null || !mounted) return;
    setState(() {
      _ctrl.text = text.length > _maxLen ? text.substring(0, _maxLen) : text;
      _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
    });
    aiPickDraft.value = null;
  }

  @override
  void dispose() {
    aiPickDraft.removeListener(_onDraft);
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _startMatching() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    final parsed = _parse(text, null);
    Map<String, dynamic> prefillFor(String cat) => parsed.cat == cat ? parsed.prefill : _parse(text, cat).prefill;

    // 매칭 화면은 "견적 게시글도 등록할까요?"를 누르면 그 카테고리를 돌려준다
    final postCat = await Navigator.of(context).push<String>(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => _AiMatchPage(text: text, parsed: parsed, prefillFor: prefillFor),
        transitionDuration: const Duration(milliseconds: 260),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ),
    );
    if (postCat == null || !mounted) return;
    widget.onOpenNeeds(postCat, {...prefillFor(postCat), '_note': text}); // 원문은 요청서 "추가로 전할 말"로
  }

  // ── 규칙 기반 파서 ───────────────────────────
  static const _catKeywords = {
    '펜션': ['펜션', '숙소', '독채', '풀빌라', '숙박', 'mt', '엠티', '1박', '2박'],
    '식당': ['식당', '회식', '식사', '뷔페', '도시락', '케이터링', '고기', '횟집', '맛집'],
    '전세버스': ['버스', '전세', '셔틀', '대절', '이동'],
    '워크숍': ['워크숍', '워크샵', '세미나', '강연', '레크', '팀빌딩', '체육대회'],
    '파티룸': ['파티룸', '파티', '생일', '대관', '종강', '뒤풀이'],
  };

  static const _generic = {
    '단체', '장소까지', '포함', '장소는', '있어요', '진행', '강사만', '기타', '상관없어요', '나눠서', '어디든',
    '근교', '시내', '외곽', '전체', '모임', '가능', '넉넉', '반입', '학과',
  };

  static const _alias = {
    '빔프로젝터': ['빔', '프로젝터'],
    '반려동물': ['반려', '강아지'],
    '고기·구이': ['고기', '구이', '삼겹'],
    '회·해산물': ['횟집', '해산물'],
    '음향·마이크': ['음향', '마이크'],
    '간식·다과': ['간식', '다과'],
  };

  bool _optionMatches(String option, String text) {
    final alias = _alias[option];
    if (alias != null) return alias.any((a) => text.contains(a));
    final tokens = option.split(RegExp(r'[ ·()/~]'));
    for (final t in tokens) {
      if (t.length >= 2 && !_generic.contains(t) && text.contains(t.toLowerCase())) return true;
    }
    return false;
  }

  int _snap(NeedField f, int v) {
    var c = v;
    if (c < f.min) c = f.min;
    if (c > f.max) c = f.max;
    final steps = ((c - f.min) / f.step).round();
    c = f.min + steps * f.step;
    if (c < f.min) c = f.min;
    if (c > f.max) c = f.max;
    return c;
  }

  _Parsed _parse(String raw, String? forceCat) {
    final t = raw.toLowerCase();

    String? cat = forceCat;
    if (cat == null) {
      var best = 0;
      _catKeywords.forEach((name, words) {
        var score = 0;
        for (final w in words) {
          if (t.contains(w)) score++;
        }
        if (score > best) {
          best = score;
          cat = name;
        }
      });
    }
    if (cat == null) return const _Parsed(null, {}, []);

    final spec = needSpec(cat!);
    NeedField? fieldOf(String key) {
      for (final f in spec) {
        if (f.key == key) return f;
      }
      return null;
    }

    final pre = <String, dynamic>{};
    final labels = <String>[];

    // 인원
    int? people;
    final pm = RegExp(r'(\d{1,3})\s*(명|인(?!승))').firstMatch(t);
    final pf = fieldOf('people');
    if (pm != null && pf != null) {
      people = _snap(pf, int.parse(pm.group(1)!));
      pre['people'] = people;
      labels.add('$people명');
    }

    // 예산
    final bm = RegExp(r'(\d{1,4})\s*만\s*원?').firstMatch(t);
    final bf = fieldOf('budget');
    if (bm != null && bf != null) {
      var v = int.parse(bm.group(1)!);
      final perPersonText = t.contains('인당') || t.contains('1인') || t.contains('명당');
      if (bf.perPerson && !perPersonText && people != null && people > 0) v = (v / people).round();
      if (!bf.perPerson && perPersonText && people != null) v = v * people;
      v = _snap(bf, v);
      pre['budget'] = v;
      labels.add(bf.perPerson ? '1인 $v만원 이하' : '$v만원 이하');
    }

    // 날짜
    final dm = RegExp(r'(\d{1,2})월\s*(\d{1,2})일').firstMatch(t);
    if (dm != null && fieldOf('date') != null) {
      final now = DateTime.now();
      final month = int.parse(dm.group(1)!);
      final day = int.parse(dm.group(2)!);
      if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
        var d = DateTime(now.year, month, day);
        if (d.isBefore(DateTime(now.year, now.month, now.day))) d = DateTime(now.year + 1, month, day);
        pre['date'] = d;
        labels.add('$month월 $day일');
      }
    }

    // 숙박 박수
    final nm = RegExp(r'(\d)\s*박').firstMatch(t);
    if (nm != null && fieldOf('nights') != null) {
      final n = int.parse(nm.group(1)!);
      final opt = n <= 1 ? '1박' : (n == 2 ? '2박' : '3박 이상');
      pre['nights'] = opt;
      labels.add(opt);
    }

    // 이용 시간
    final hm = RegExp(r'(\d{1,2})\s*시간').firstMatch(t);
    final hf = fieldOf('hours');
    if (hm != null && hf != null) {
      final h = _snap(hf, int.parse(hm.group(1)!));
      pre['hours'] = h;
      labels.add('$h시간');
    }

    // 출발지 → 도착지
    if (cat == '전세버스') {
      final rm = RegExp(r'(\S+?)에서\s*(\S+?)(?:으로|로|까지)').firstMatch(raw);
      if (rm != null) {
        pre['from'] = rm.group(1)!;
        pre['to'] = rm.group(2)!;
        labels.add('${rm.group(1)} → ${rm.group(2)}');
      }
    }

    // 켜고 끄는 항목
    if (fieldOf('bbq') != null && (t.contains('바베큐') || t.contains('바비큐') || t.contains('bbq'))) {
      pre['bbq'] = true;
      labels.add('바비큐');
    }
    if (fieldOf('alcohol') != null && (t.contains('술') || t.contains('주류') || t.contains('소주') || t.contains('맥주'))) {
      pre['alcohol'] = true;
      labels.add('주류 가능');
    }
    if (cat == '식당' && fieldOf('room') != null && (t.contains('룸') || t.contains('단독'))) {
      pre['room'] = true;
      labels.add('단독 룸');
    }

    // 지역 — 말한 곳을 요청서의 지역 선택지로 바꾼다 (가평 → 경기, 강릉 → 강원).
    // 전에는 "가평에서"라고 해도 기본값(청주·충북 근교)으로 남아 엉뚱한 지역 사장님에게 보였다
    final rf = fieldOf('region');
    if (rf != null) {
      const areaOf = {
        '가평': '경기', '양평': '경기', '서울': '경기', '경기': '경기',
        '강릉': '강원', '속초': '강원', '춘천': '강원', '강원': '강원',
        '세종': '대전', '대전': '대전', '공주': '충남', '충남': '충남',
        '청주': '청주', '충주': '충북', '제천': '충북', '보은': '충북', '괴산': '충북', '충북': '충북',
      };
      for (final e in areaOf.entries) {
        if (!t.contains(e.key)) continue;
        final opt = rf.options.where((o) => o.contains(e.value)).firstOrNull;
        if (opt != null) {
          pre['region'] = opt;
          labels.add(opt);
          break;
        }
      }
    }

    // 고르는 항목 / 여러 개 고르는 항목
    for (final f in spec) {
      if (f.type == NeedType.single) {
        for (final o in f.options) {
          if (_optionMatches(o, t)) {
            if (!pre.containsKey(f.key)) {
              pre[f.key] = o;
              labels.add(o);
            }
            break;
          }
        }
      } else if (f.type == NeedType.multi) {
        final picked = <String>[];
        for (final o in f.options) {
          if (_optionMatches(o, t)) picked.add(o);
        }
        if (picked.isNotEmpty) {
          pre[f.key] = picked;
          labels.addAll(picked);
        }
      }
    }

    return _Parsed(cat, pre, labels);
  }

  // ── 1. 조건 입력 화면 ─────────────────────────
  @override
  Widget build(BuildContext context) {
    super.build(context);
    final empty = _ctrl.text.trim().isEmpty;
    // 키보드가 올라오면 남은 높이가 절반이라 큰 글씨에서 제목·안내만으로 넘쳤다(6px) — 높이가 모자라면 안내 문구를 접는다.
    // (Scaffold 안이라 키보드 높이는 0으로 보여, 남은 높이로 판단한다)
    return LayoutBuilder(builder: (context, box) {
    // 키보드 없을 때 작은 폰·1.4배는 약 540, 키보드가 올라오면 약 240 — 그 사이(글자 배율에 따라 400~480)를 기준으로
    final typing = box.maxHeight < 200 + MediaQuery.textScalerOf(context).scale(200);
    // 탭으로 고르기 줄은 높이가 넉넉할 때만 (작은 폰·큰 글씨는 입력칸이 너무 작아진다 — 그땐 예시 문장 버튼)
    final roomy = box.maxHeight >= 360 + MediaQuery.textScalerOf(context).scale(240);
    return Container(
      decoration: _Ai.background,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.onBack != null) ...[
              _CircleIconButton(icon: Icons.arrow_back_rounded, onTap: widget.onBack!),
              SizedBox(height: typing ? 12 : 22),
            ] else
              const SizedBox(height: 12),
            const Text('어떤 공간을 찾고\n계신가요?',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: _Ai.text, height: 1.3, letterSpacing: -0.8)),
            if (!typing) ...[
              const SizedBox(height: 10),
              Text(roomy ? '버튼으로 고르거나, 날짜·예산·원하는 시설까지\n자유롭게 적어주세요' : '지역, 날짜, 인원, 예산, 원하는 시설을\n자유롭게 적어주세요',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _Ai.sub, height: 1.45)),
            ],
            SizedBox(height: typing ? 12 : 18),
            if (roomy) ...[
              _quickPicks(),
              const SizedBox(height: 4),
            ],
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: _Ai.glass,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: _Ai.glassBorder, width: 1.2),
                ),
                // 예시 글(최대 8줄)이 칸보다 길면 칸 위로 넘쳐 안내 문구를 덮었다(작은 폰·큰 글씨) — 칸 높이에 들어가는 줄 수만큼만
                child: LayoutBuilder(builder: (context, box) {
                  final line = MediaQuery.textScalerOf(context).scale(15) * 1.65;
                  final hintLines = ((box.maxHeight - 60) / line).floor().clamp(1, 8);
                  return Stack(
                  children: [
                    Positioned.fill(
                      child: TextField(
                        controller: _ctrl,
                        maxLines: null,
                        expands: true,
                        maxLength: _maxLen,
                        textAlignVertical: TextAlignVertical.top,
                        cursorColor: _Ai.yellow,
                        onChanged: (v) => setState(() {
                          if (v.trim().isEmpty) {
                            _quick.clear(); // 글을 다 지우면 고른 버튼도 함께 푼다
                            _lastQuick = '';
                          }
                        }),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w400, color: _Ai.text, height: 1.65),
                        decoration: InputDecoration(
                          hintText: keepWords(_exampleHint()), // 예시 글이 단어 중간에서 줄바꿈되지 않게 (입력값에는 넣지 않음)
                          hintMaxLines: hintLines,
                          hintStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w400, color: _Ai.faint, height: 1.65),
                          border: InputBorder.none,
                          counterText: '',
                          contentPadding: EdgeInsets.fromLTRB(20, 20, 20, 40),
                        ),
                      ),
                    ),
                    // 처음 쓰는 사람이 긴 글을 다 치지 않고도 바로 해 보게 — 예시 문장을 그대로 채운다 (고쳐 쓸 수 있다)
                    if (empty)
                      Positioned(
                        left: 14,
                        bottom: 6,
                        child: TextButton.icon(
                          onPressed: () => setState(() {
                            _ctrl.text = _exampleHint().replaceFirst('예) ', '');
                            _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
                          }),
                          icon: const Icon(Icons.auto_awesome, size: 14, color: _Ai.yellow),
                          label: const Text('예시 문장으로 해보기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: _Ai.yellow)),
                        ),
                      ),
                    Positioned(
                      right: 18,
                      bottom: 14,
                      child: Text('${_ctrl.text.length}/$_maxLen',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: _Ai.faint)),
                    ),
                  ],
                );
                }),
              ),
            ),
            const SizedBox(height: 20),
            _YellowButton(
              label: 'AI 매칭 시작하기',
              trailing: Icons.arrow_forward_rounded,
              onTap: empty ? null : _startMatching,
            ),
          ],
        ),
      ),
    );
    });
  }
}

// ════════════════════════════════════════════════
// 2. AI 매칭 대기 화면 → 3. 알림 전송 완료 화면
// ════════════════════════════════════════════════
/// 입력 예시 — 날짜가 지나 보이지 않게 일주일 뒤 첫 토요일로, 지역은 데모 서비스가 있는 청주로
String _exampleHint() {
  var d = DateTime.now().add(const Duration(days: 7));
  while (d.weekday != DateTime.saturday) {
    d = d.add(const Duration(days: 1));
  }
  final n = d.add(const Duration(days: 1));
  final range = d.month == n.month ? '${d.month}월 ${d.day}일~${n.day}일' : '${d.month}월 ${d.day}일~${n.month}월 ${n.day}일';
  return '예) $range 1박, 청주 근처로 찾고 있어요. 인원은 20명 정도이고 1인당 3~5만원 선이면 좋겠어요. '
      '바비큐장이랑 노래방이 있으면 더 좋고, 주차 공간도 넉넉했으면 해요!';
}

String _man(int won) {
  final v = won / 10000;
  final s = v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);
  return '$s만원';
}

/// Mock 모드 전용 로컬 매칭 — 등록된 서비스(데모 카탈로그)에서 조건과 잘 맞는 순서로 고른다.
/// 실제 모드에서는 ApiService.fetchAiMatches (POST /ai-pick/matches) 결과를 쓴다.
List<AiMatchItem> _localMatches(String text, _Parsed parsed) {
  final t = text.toLowerCase();
  final out = <AiMatchItem>[];

  double fit(String cat, List<String> chips, double rating, int reviews) {
    var s = rating * 10 + (reviews > 100 ? 5 : reviews / 20);
    if (parsed.cat == cat) s += 50;
    for (final c in chips) {
      for (final w in c.split(RegExp(r'[ ·]'))) {
        if (w.length >= 2 && t.contains(w.toLowerCase())) s += 12;
      }
    }
    return s;
  }

  // 사용자가 말한 지역 — 서비스 지역에 들어 있으면 일치
  const regionWords = ['청주', '충북', '충주', '제천', '보은', '괴산', '세종', '대전', '가평', '강릉', '서울'];
  final saidRegions = regionWords.where(t.contains).toList();
  // 사용자가 고른 편의·특징 (요청서 항목 중 켜고 끄는 것·여러 개 고르는 것)
  final saidFeatures = [
    if (parsed.prefill['bbq'] == true) '바비큐',
    for (final v in parsed.prefill.values)
      if (v is List) ...v.whereType<String>(),
  ];
  final people = parsed.prefill['people'] as int?;
  final budgetMan = parsed.prefill['budget'] as int?;

  final mine = ApiService.mockMyServiceIds;
  for (final s in kServices) {
    if (parsed.cat != null && s.category != parsed.cat) continue;
    if (mine.contains(s.id)) continue; // 내 서비스에 나 자신이 알림을 보내지 않게
    final won = int.tryParse(s.price.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
    final rating = double.tryParse(s.score) ?? 0;
    final reviews = int.tryParse(s.reviewCount) ?? 0;
    final unit = priceUnitOf(s.category); // 서버 결과와 같은 "1박 15만원~" 표기

    // 서버 AI 픽처럼 "말한 조건 중 몇 개를 만족하는지" — 카테고리·지역·수용 인원·예산·편의시설
    final matched = <String>[], missed = <String>[];
    void check(String label, bool ok) => (ok ? matched : missed).add(label);
    if (parsed.cat != null) check(parsed.cat!, true);
    for (final r in saidRegions) {
      check(r, s.location.contains(r));
    }
    if (people != null && s.options.isNotEmpty) {
      final cap = s.options.map((o) => o.capacity).reduce((a, b) => a > b ? a : b);
      check('$people명 수용', cap >= people);
    }
    if (budgetMan != null && won > 0) check(won <= budgetMan * 10000 ? '예산 이내' : '예산 초과', won <= budgetMan * 10000);
    final haystack = [s.title, s.description, ...s.chips, ...s.highlights, for (final o in s.options) ...o.amenities].join(' ');
    for (final f in saidFeatures) {
      check(f, f.split(RegExp(r'[·\s]')).any((w) => w.length >= 2 && haystack.contains(w)));
    }
    final total = matched.length + missed.length;

    out.add(AiMatchItem(
      serviceId: s.id, category: s.category, title: s.title, region: s.location,
      priceLabel: won > 0 ? '${unit.isEmpty ? '' : '$unit '}${_man(won)}~' : '가격 문의', rating: rating, reviewCount: reviews,
      score: fit(s.category, [...s.chips, s.location], rating, reviews) + matched.length * 20 - missed.length * 10,
      matchPercent: total == 0 ? null : (matched.length * 100 / total).round(),
      matched: matched,
      missed: missed,
    ));
  }
  out.sort((a, b) => b.score.compareTo(a.score));
  return out.take(12).toList();
}

enum _Phase { searching, error, result, sent }

class _AiMatchPage extends StatefulWidget {
  final String text;
  final _Parsed parsed;
  final Map<String, dynamic> Function(String cat) prefillFor;
  const _AiMatchPage({required this.text, required this.parsed, required this.prefillFor});

  @override
  State<_AiMatchPage> createState() => _AiMatchPageState();
}

class _AiMatchPageState extends State<_AiMatchPage> {
  _Phase _phase = _Phase.searching;
  List<AiMatchItem> _matches = const [];
  final _selected = <String>{};
  bool _sending = false;
  int _sentCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _phase = _Phase.searching);
    try {
      // 너무 빨리 끝나도 "찾는 중" 단계(0.6초 간격 3단계)가 다 보이도록
      final results = await Future.wait([
        ApiService.fetchAiMatches(query: widget.text, category: widget.parsed.cat, conditions: widget.parsed.prefill),
        Future.delayed(const Duration(milliseconds: 1900)),
      ]);
      if (!mounted) return;
      // 사장님이기도 한 손님에게 자기 서비스를 매칭하지 않는다 (서버는 알림 보낼 때만 뺀다)
      final me = UserSession.instance.userId;
      final mine = {for (final s in kServices) if (me != null && s.hostId == me) s.id};
      final list = ((results[0] as List<AiMatchItem>?) ?? _localMatches(widget.text, widget.parsed)).where((m) => !mine.contains(m.serviceId)).toList();
      setState(() {
        _matches = list;
        _selected
          ..clear()
          ..addAll(list.take(3).map((m) => m.serviceId));
        _phase = _Phase.result;
      });
    } catch (_) {
      if (mounted) setState(() => _phase = _Phase.error);
    }
  }

  /// 알림·게시글에 쓸 카테고리 — 글에서 못 읽었으면 선택한 곳 중 첫 번째 기준
  String get _category =>
      widget.parsed.cat ?? _matches.firstWhere((m) => _selected.contains(m.serviceId), orElse: () => _matches.first).category;

  bool get _allSelected => _matches.isNotEmpty && _selected.length == _matches.length;

  void _toggleAll(bool on) => setState(() {
        _selected.clear();
        if (on) _selected.addAll(_matches.map((m) => m.serviceId));
      });

  Future<void> _send() async {
    if (_sending || _selected.isEmpty) return;
    setState(() => _sending = true);
    final cat = _category;
    try {
      final count = await ApiService.sendAiPickNotifications(
        query: widget.text,
        category: cat,
        conditions: widget.prefillFor(cat),
        serviceIds: _matches.where((m) => _selected.contains(m.serviceId)).map((m) => m.serviceId).toList(),
      );
      if (!mounted) return;
      setState(() {
        _sending = false;
        _sentCount = count;
        _phase = _Phase.sent;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e is ApiException ? e.message : '알림을 보내지 못했어요. 잠시 후 다시 시도해주세요.'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    switch (_phase) {
      case _Phase.searching:
        body = _buildSearching();
      case _Phase.error:
        body = _buildMessage(
          key: 'error',
          title: '매칭 결과를 불러오지 못했어요',
          sub: '네트워크 상태를 확인하고 다시 시도해주세요',
          button: '다시 시도',
          onTap: _load,
        );
      case _Phase.result:
        body = _matches.isEmpty
            // 맞는 곳이 없을 때가 역매칭이 필요한 순간 — 조건을 올려 두면 사장님이 먼저 제안할 수 있다
            ? widget.parsed.cat != null
                ? _buildMessage(
                    key: 'empty',
                    title: '지금 등록된 곳 중엔 딱 맞는 곳이 없어요',
                    sub: '조건을 올려 두면 맞는 사장님이 먼저 제안을 보내요',
                    button: '요청 올려서 제안 받기',
                    onTap: () => Navigator.of(context).pop(widget.parsed.cat),
                    secondary: '다시 적기',
                    onSecondary: () => Navigator.of(context).pop(),
                  )
                : _buildMessage(
                    key: 'empty',
                    title: '조건에 맞는 곳을 못 찾았어요',
                    sub: '지역·인원·원하는 시설을 조금 더 적어주세요',
                    button: '다시 적기',
                    onTap: () => Navigator.of(context).pop(),
                  )
            : _buildResult();
      case _Phase.sent:
        body = _buildSent();
    }
    return Scaffold(
      backgroundColor: _Ai.bgTop,
      body: Container(
        decoration: _Ai.background,
        child: Stack(
          children: [
            const Positioned.fill(child: _Sparkles()),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 16, 0),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _CircleIconButton(icon: Icons.close_rounded, onTap: () => Navigator.of(context).pop()),
                    ),
                  ),
                  Expanded(
                    child: AnimatedSwitcher(duration: const Duration(milliseconds: 350), child: body),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bigIcon() => Container(
        width: 76,
        height: 76,
        decoration: BoxDecoration(
          gradient: _Ai.iconGradient,
          borderRadius: BorderRadius.circular(22),
          boxShadow: const [BoxShadow(color: Color(0x66F56CC0), blurRadius: 30, offset: Offset(0, 10))],
        ),
        child: const Icon(Icons.auto_awesome, size: 34, color: Colors.white),
      );

  // 기다리는 동안 AI가 하는 일을 단계로 보여 준다 — 전에는 "고르는 중…" 한 줄이 멈춰 있어
  // 실서버 응답이 몇 초 걸리면(시연 4단계) 멈춘 것처럼 보였다. 첫 단계에는 문장에서 읽어 낸 조건을 칩으로
  Widget _buildSearching() {
    final read = [if (widget.parsed.cat != null) widget.parsed.cat!, ...widget.parsed.labels];
    return Center(
      key: const ValueKey('searching'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _bigIcon(),
            const SizedBox(height: 22),
            const Text('AI가 딱 맞는 곳을 찾고 있어요',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _Ai.text)),
            const SizedBox(height: 24),
            _SearchSteps(steps: [
              ('문장에서 조건을 읽었어요', read),
              ('사장님 서비스 ${kServices.length}곳과 비교하는 중', const <String>[]),
              ('잘 맞는 순서로 정리하는 중', const <String>[]),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _buildMessage({required String key, required String title, required String sub, required String button, required VoidCallback onTap, String? secondary, VoidCallback? onSecondary}) {
    return Center(
      key: ValueKey(key),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _Ai.text)),
            const SizedBox(height: 8),
            Text(sub, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: _Ai.sub)),
            const SizedBox(height: 24),
            _YellowButton(label: button, onTap: onTap),
            if (secondary != null && onSecondary != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: onSecondary,
                child: Text(secondary, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _Ai.sub)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── 3. 알림 전송 완료 ─────────────────────────
  Widget _buildSent() {
    return Padding(
      key: const ValueKey('sent'),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _bigIcon(),
                  const SizedBox(height: 26),
                  Text('$_sentCount곳의 사장님에게',
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: _Ai.yellow, letterSpacing: -0.5)),
                  const SizedBox(height: 2),
                  const Text('알림을 보냈어요!',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: _Ai.text, letterSpacing: -0.5)),
                  const SizedBox(height: 14),
                  const Text('기다리시면 사장님이 찾아와요',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: _Ai.sub)),
                  const SizedBox(height: 22),
                  const _LoadingDots(),
                ],
              ),
            ),
          ),
          const Text('더 많은 응답을 받고 싶다면?', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: _Ai.sub)),
          const SizedBox(height: 12),
          _YellowButton(
            label: '요청도 올려서 제안 더 받기',
            leading: Icons.auto_awesome,
            onTap: () => Navigator.of(context).pop(_category),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('괜찮아요, 이대로 할게요', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _Ai.sub)),
          ),
        ],
      ),
    );
  }

  Widget _buildResult() {
    return Column(
      key: const ValueKey('result'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(gradient: _Ai.iconGradient, borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.auto_awesome, size: 22, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: '${_matches.length}개의 서비스', style: const TextStyle(color: _Ai.yellow)),
                        const TextSpan(text: '를 찾았어요!'),
                      ]),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _Ai.text, letterSpacing: -0.4),
                    ),
                    const SizedBox(height: 3),
                    const Text('마음에 드는 사장님에게 알림을 보내보세요',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: _Ai.sub)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              _AiSwitch(value: _allSelected, onChanged: _toggleAll, small: true),
              const SizedBox(width: 8),
              const Text('전체 선택', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _Ai.text)),
              const Spacer(),
              Text('${_selected.length}곳 선택됨',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: _Ai.yellow)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            itemCount: _matches.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, i) => _buildCard(_matches[i], i + 1),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          child: _YellowButton(
            label: _sending ? '보내는 중…' : '선택한 사장님에게 알림 보내기(${_selected.length})',
            leading: Icons.notifications_active_rounded,
            onTap: (_selected.isEmpty || _sending) ? null : _send,
          ),
        ),
        Center(
          child: TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('나중에 보낼게요', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _Ai.sub)),
          ),
        ),
      ],
    );
  }

  /// 이 서비스가 사용자가 말한 조건(키워드)의 몇 %를 만족하는지, 어떤 키워드가 맞고 빠졌는지
  Widget _buildMatchSection(AiMatchItem m) {
    final pct = (m.matchPercent ?? 0).clamp(0, 100);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('조건 $pct% 일치',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _Ai.yellow)),
            const SizedBox(width: 8),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: pct / 100,
                  minHeight: 4,
                  backgroundColor: _Ai.glassBorder,
                  valueColor: const AlwaysStoppedAnimation(_Ai.yellow),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final k in m.matched) _keywordChip(k, true),
            for (final k in m.missed) _keywordChip(k, false),
          ],
        ),
      ],
    );
  }

  Widget _keywordChip(String label, bool ok) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: ok ? const Color(0x26FFD25C) : const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: ok ? const Color(0x66FFD25C) : _Ai.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ok ? Icons.check_rounded : Icons.close_rounded, size: 11, color: ok ? _Ai.yellow : _Ai.faint),
          const SizedBox(width: 3),
          Text(label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: ok ? _Ai.text : _Ai.faint,
              )),
        ],
      ),
    );
  }

  /// "30명 수용 (객실 4개)" → 여러 객실·차량을 묶은 기준이면 안내 문구, 아니면 null
  static String? _multiUnit(AiMatchItem m) {
    for (final k in m.matched) {
      final r = RegExp(r'\((\S+) (\d+)개\)').firstMatch(k);
      if (r != null && int.parse(r.group(2)!) >= 2) {
        return '${r.group(1)} ${r.group(2)}개를 함께 쓰는 기준이에요. 바로 예약은 ${r.group(1)} 하나씩이라, 알림을 보내 사장님 제안으로 받는 게 편해요';
      }
    }
    return null;
  }

  /// 등록된 서비스 목록에서 이 결과의 서비스 — 사진·상세 화면에 쓴다 (못 찾으면 null)
  static ServiceItem? _serviceOf(AiMatchItem m) => kServices.where((s) => s.id == m.serviceId).firstOrNull;

  /// 초창기 화면의 장점: 결과마다 순위 번호 + 실제 사진 — 아이콘만 셋이면 어디가 어딘지 구분이 안 됐다
  Widget _thumb(AiMatchItem m, int rank) {
    final url = _serviceOf(m)?.imageUrl;
    // 사진이 없거나 불러오는 중·실패면 카테고리 아이콘 (어두운 화면에 흰 빈칸이 뜨지 않게)
    final icon = Container(
      decoration: const BoxDecoration(gradient: _Ai.iconGradient),
      alignment: Alignment.center,
      child: Icon(catMeta(m.category).icon, size: 24, color: Colors.white),
    );
    return SizedBox(
      width: 60,
      height: 60,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: url != null && url.isNotEmpty
                  ? Image(
                      image: ResizeImage.resizeIfNeeded(240, null, appImageProvider(url)),
                      fit: BoxFit.cover,
                      frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : icon,
                      errorBuilder: (_, _, _) => icon,
                    )
                  : icon,
            ),
          ),
          Positioned(
            left: -6,
            top: -6,
            child: Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: rank == 1 ? _Ai.yellow : const Color(0xFF3A2470),
                shape: BoxShape.circle,
                border: Border.all(color: _Ai.glassBorder, width: 1.2),
              ),
              child: Text('$rank',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: rank == 1 ? const Color(0xFF2A1A00) : _Ai.text)),
            ),
          ),
        ],
      ),
    );
  }

  void _openDetail(ServiceItem s) {
    Navigator.of(context).push(SlideRoute(page: ServiceDetailPage(
      item: s,
      onBack: () => Navigator.of(context).pop(),
      onRequestQuote: () => Navigator.of(context).pop(),
    )));
  }

  Widget _buildCard(AiMatchItem m, int rank) {
    final service = _serviceOf(m);
    final on = _selected.contains(m.serviceId);
    void toggle(bool v) => setState(() => v ? _selected.add(m.serviceId) : _selected.remove(m.serviceId));
    return GestureDetector(
      onTap: () => toggle(!on),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: on ? const Color(0x1FFFFFFF) : _Ai.glass,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: on ? const Color(0x66FFD25C) : _Ai.glassBorder, width: 1.2),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start, // 사진을 이름 줄에 맞춘다 (가운데면 위가 비어 보였다)
          children: [
            Padding(padding: const EdgeInsets.only(top: 4), child: _thumb(m, rank)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: _Ai.text)),
                  const SizedBox(height: 4),
                  // 리뷰 없는 서비스는 다른 화면처럼 ★0.0(0) 대신 "신규"
                  Text('${m.region} · ${m.priceLabel} · ${m.reviewCount == 0 ? '신규' : '★${m.rating.toStringAsFixed(1)}(${m.reviewCount})'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: _Ai.sub, height: 1.4)),
                  if (m.matchPercent != null) ...[
                    const SizedBox(height: 8),
                    _buildMatchSection(m),
                  ],
                  // 인원이 정원보다 많으면 서버가 "30명 수용 (객실 4개)"처럼 여러 개 기준으로 맞췄다는 뜻인데,
                  // 바로 예약은 옵션 하나의 정원까지만 받아 이 금액으로는 예약할 수 없다(로직 점검 L-10) → 제안으로 받게 안내
                  if (_multiUnit(m) case final note?) ...[
                    const SizedBox(height: 6),
                    Text(keepWords(note), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _Ai.sub, height: 1.4)),
                  ],
                  // 카드를 누르면 선택이 바뀌니, 사진·옵션을 보려면 따로 — 초창기 결과 카드의 "상세 보기"
                  if (service != null)
                    GestureDetector(
                      onTap: () => _openDetail(service),
                      behavior: HitTestBehavior.opaque,
                      child: const Padding(
                        padding: EdgeInsets.only(top: 8, bottom: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(child: Text('사진·가격 자세히 보기', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _Ai.yellow))),
                            Icon(Icons.chevron_right_rounded, size: 16, color: _Ai.yellow),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _AiSwitch(value: on, onChanged: toggle),
          ],
        ),
      ),
    );
  }
}

/// 배경에 반짝이는 작은 별
class _Sparkles extends StatelessWidget {
  const _Sparkles();

  static const _stars = [
    (0.12, 0.16, 3.0), (0.22, 0.24, 2.0), (0.82, 0.30, 2.0), (0.10, 0.70, 2.0),
    (0.88, 0.62, 2.5), (0.55, 0.08, 2.0), (0.70, 0.86, 2.0),
  ];

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (_, c) => Stack(
          children: [
            for (final s in _stars)
              Positioned(
                left: c.maxWidth * s.$1,
                top: c.maxHeight * s.$2,
                child: Container(
                  width: s.$3,
                  height: s.$3,
                  decoration: const BoxDecoration(
                    color: Color(0xCCFFFFFF),
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: Color(0x88FFFFFF), blurRadius: 6)],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// ● ○ ○ ○ — 차례로 노랗게 켜지는 점
/// AI 매칭 진행 단계 — 0.6초마다 한 단계씩 나타나고, 지난 단계는 체크로 바뀐다 (마지막 단계는 결과가 올 때까지 진행 중)
class _SearchSteps extends StatefulWidget {
  final List<(String, List<String>)> steps;
  const _SearchSteps({required this.steps});

  @override
  State<_SearchSteps> createState() => _SearchStepsState();
}

class _SearchStepsState extends State<_SearchSteps> {
  int _shown = 1;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 600), (t) {
      if (_shown >= widget.steps.length) {
        t.cancel();
        return;
      }
      setState(() => _shown++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < widget.steps.length; i++)
          AnimatedOpacity(
            opacity: i < _shown ? 1 : 0,
            duration: const Duration(milliseconds: 300),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: i < _shown - 1
                        ? const Icon(Icons.check_circle_rounded, size: 20, color: _Ai.yellow)
                        : const Padding(
                            padding: EdgeInsets.all(3),
                            child: CircularProgressIndicator(strokeWidth: 2.2, color: _Ai.yellow),
                          ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.steps[i].$1,
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: i < _shown - 1 ? _Ai.sub : _Ai.text)),
                        if (widget.steps[i].$2.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final c in widget.steps[i].$2)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: _Ai.glass,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: _Ai.glassBorder),
                                  ),
                                  child: Text(c, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _Ai.text)),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _LoadingDots extends StatefulWidget {
  const _LoadingDots();

  @override
  State<_LoadingDots> createState() => _LoadingDotsState();
}

class _LoadingDotsState extends State<_LoadingDots> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final active = (_c.value * 4).floor() % 4;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(4, (i) {
            final on = i == active;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: on ? 8 : 6,
              height: on ? 8 : 6,
              decoration: BoxDecoration(color: on ? _Ai.yellow : const Color(0x59FFFFFF), shape: BoxShape.circle),
            );
          }),
        );
      },
    );
  }
}

// ── 공용 위젯 ───────────────────────────────────
class _CircleIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _CircleIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // 화면 읽기 프로그램이 "버튼"이라고만 읽지 않게 이름을 붙인다
    return Tooltip(
      message: icon == Icons.close_rounded ? '닫기' : '뒤로',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          decoration: const BoxDecoration(color: Color(0x26FFFFFF), shape: BoxShape.circle),
          child: Icon(icon, size: 20, color: Colors.white),
        ),
      ),
    );
  }
}

class _YellowButton extends StatelessWidget {
  final String label;
  final IconData? leading;
  final IconData? trailing;
  final VoidCallback? onTap;
  const _YellowButton({required this.label, this.leading, this.trailing, this.onTap});

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final fg = enabled ? _Ai.btnText : _Ai.sub; // 비활성은 흐린 노랑 대신 유리 배경으로 또렷하게 구분
    return GestureDetector(
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: 1,
        child: Container(
          width: double.infinity,
          height: 56,
          decoration: BoxDecoration(
            gradient: !enabled ? null : const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_Ai.yellowTop, _Ai.yellowBottom],
            ),
            color: enabled ? null : _Ai.glass,
            border: enabled ? null : Border.all(color: _Ai.glassBorder),
            borderRadius: BorderRadius.circular(28),
            boxShadow: enabled
                ? const [BoxShadow(color: Color(0x55F5A623), blurRadius: 18, offset: Offset(0, 6))]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (leading != null) ...[
                Icon(leading, size: 18, color: fg),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: fg)),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                Icon(trailing, size: 18, color: fg),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AiSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool small;
  const _AiSwitch({required this.value, required this.onChanged, this.small = false});

  @override
  Widget build(BuildContext context) {
    final w = small ? 34.0 : 44.0;
    final h = small ? 20.0 : 26.0;
    final knob = h - 6;
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: w,
        height: h,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          gradient: value ? const LinearGradient(colors: [_Ai.yellowTop, _Ai.yellowBottom]) : null,
          color: value ? null : const Color(0x33FFFFFF),
          borderRadius: BorderRadius.circular(h),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: knob,
            height: knob,
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
          ),
        ),
      ),
    );
  }
}

/// 탭으로 고르기 버튼 — 고르면 노란색
class _QuickChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _QuickChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? _Ai.yellow : _Ai.glass,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? _Ai.yellow : _Ai.glassBorder, width: 1.2),
        ),
        child: Text(label,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: selected ? _Ai.btnText : _Ai.text)),
      ),
    );
  }
}
