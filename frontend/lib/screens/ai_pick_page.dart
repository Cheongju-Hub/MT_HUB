import 'package:flutter/material.dart';
import 'dart:async';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';
import 'service_detail_page.dart';

class AiPickPage extends StatefulWidget {
  final VoidCallback onNavigateToQuote;
  final VoidCallback? onNavigateToSearch; // ✅ AI픽 결과에서 탐색탭 이동
  final void Function(String hostName)? onNavigateToChat; // ✅ AI픽 결과에서 채팅 바로 이동
  const AiPickPage({super.key, required this.onNavigateToQuote, this.onNavigateToSearch, this.onNavigateToChat});

  @override
  State<AiPickPage> createState() => _AiPickPageState();
}

class _AiPickPageState extends State<AiPickPage> with AutomaticKeepAliveClientMixin {
  int? _selectedPeople;
  int? _selectedNights;
  String? _selectedRegion;
  final Map<String, bool> _selectedFeatures = {
    '바베큐': false, '수영장': false, '노래방': false,
    '취사': false, '주차': false, '반려동물': false,
    '단독사용': false, '오션뷰': false,
  };
  bool _isMatching = false;
  bool _showResult = false;
  ServiceItem? _selectedDetail; // ✅ AI픽 결과 → 서비스 상세 진입

  static const List<int> _peopleOptions = [10, 20, 30, 40, 50, 60, 80, 100];
  static const List<int> _nightOptions = [1, 2, 3, 4, 5];
  static const List<String> _regions = ['강원도', '경기도', '충청도', '전라도', '경상도', '제주도'];
  final _peopleCtrl = TextEditingController();

  @override
  void dispose() {
    _peopleCtrl.dispose();
    super.dispose();
  }

  void _startMatching() async {
    if (_selectedPeople == null || _selectedNights == null || _selectedRegion == null) return;
    setState(() => _isMatching = true);
    await Future.delayed(const Duration(milliseconds: 2200));
    if (!mounted) return;
    setState(() { _isMatching = false; _showResult = true; });
  }

  @override
  bool get wantKeepAlive => true; // ✅ 탭 전환 시 상태 유지
  @override
  Widget build(BuildContext context) {
    super.build(context);
    // ✅ 서비스 상세 분기
    if (_selectedDetail != null) {
      return ServiceDetailPage(
        item: _selectedDetail!,
        onBack: () => setState(() => _selectedDetail = null),
        onRequestQuote: () {
          setState(() => _selectedDetail = null);
          widget.onNavigateToQuote();
        },
        onNavigateToChat: widget.onNavigateToChat, // ✅ AI픽 결과 → 상세 → 채팅 바로 이동
      );
    }
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea( // ✅ 상태바 침범 방지
        child: _isMatching
            ? _buildMatchingAnimation()
            : _showResult
                ? _buildResultView()
                : _buildInputView(),
      ),
    );
  }

  // ── 조건 입력 화면 ────────────────────────────
  Widget _buildInputView() {
    final allSelected = _selectedPeople != null && _selectedNights != null && _selectedRegion != null;
    return ListView(
      physics: const BouncingScrollPhysics(),
      children: [
        // 헤더
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.primary, AppColors.purple3],
            ),
          ),
          padding: const EdgeInsets.fromLTRB(22, 28, 22, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: Colors.white.withAlpha(51), borderRadius: BorderRadius.circular(20)),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_awesome, color: Colors.white, size: 13),
                    SizedBox(width: 5),
                    Text('AI 매칭', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text('조건을 알려주면\nAI가 딱 맞는 서비스를\n찾아드려요', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900, height: 1.25, letterSpacing: -0.8)),
              const SizedBox(height: 8),
              Text('숙소 · 버스 · 장비 · 케이터링 동시 매칭', style: TextStyle(color: Colors.white.withAlpha(191), fontSize: 12, fontWeight: FontWeight.w600)),
            ],
          ),
        ),

        const SizedBox(height: 8),

        // 인원 선택
        _buildPickSection(
          label: '인원이 몇 명인가요?',
          icon: Icons.groups_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 고정폭 칩 — 4열 그리드로 균등 배치
              GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.2,
                children: _peopleOptions.map((n) {
                  final isSel = _selectedPeople == n;
                  return GestureDetector(
                    onTap: () {
                      setState(() => _selectedPeople = n);
                      _peopleCtrl.text = '$n';
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      decoration: BoxDecoration(
                        color: isSel ? AppColors.primary : AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: isSel ? AppColors.primary : AppColors.border, width: 1.5),
                      ),
                      child: Center(
                        child: Text('$n명', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: isSel ? Colors.white : AppColors.mid)),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              // 직접 입력 — 100명+ 대응
              Container(
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _selectedPeople != null && !_peopleOptions.contains(_selectedPeople) ? AppColors.primary : AppColors.border,
                    width: 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    const Padding(padding: EdgeInsets.only(left: 12), child: Icon(Icons.edit_outlined, size: 15, color: AppColors.light)),
                    Expanded(
                      child: TextField(
                        controller: _peopleCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark),
                        decoration: const InputDecoration(
                          hintText: '직접 입력 (100명 이상)',
                          hintStyle: TextStyle(fontSize: 12, color: AppColors.light),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                          isDense: true,
                        ),
                        onChanged: (v) {
                          final n = int.tryParse(v);
                          if (n != null && n >= 5 && n <= 500) setState(() => _selectedPeople = n);
                        },
                      ),
                    ),
                    const Padding(padding: EdgeInsets.only(right: 12), child: Text('명', style: TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600))),
                  ],
                ),
              ),
            ],
          ),
        ),

        // 박수 선택
        _buildPickSection(
          label: '몇 박 예정인가요?',
          icon: Icons.nights_stay_rounded,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _nightOptions.map((n) {
              final isSel = _selectedNights == n;
              return GestureDetector(
                onTap: () => setState(() => _selectedNights = n),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                  decoration: BoxDecoration(
                    color: isSel ? AppColors.primary : AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: isSel ? AppColors.primary : AppColors.border, width: 1.5),
                  ),
                  child: Text('$n박', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: isSel ? Colors.white : AppColors.mid)),
                ),
              );
            }).toList(),
          ),
        ),

        // 지역 선택
        _buildPickSection(
          label: '어느 지역으로 가고 싶으세요?',
          icon: Icons.location_on_rounded,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _regions.map((r) {
              final isSel = _selectedRegion == r;
              return GestureDetector(
                onTap: () => setState(() => _selectedRegion = r),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  decoration: BoxDecoration(
                    color: isSel ? AppColors.primary : AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: isSel ? AppColors.primary : AppColors.border, width: 1.5),
                  ),
                  child: Text(r, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: isSel ? Colors.white : AppColors.mid)),
                ),
              );
            }).toList(),
          ),
        ),

        // 원하는 조건 (멀티선택)
        _buildPickSection(
          label: '원하는 시설을 골라주세요',
          icon: Icons.checklist_rounded,
          isRequired: false,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _selectedFeatures.keys.map((f) {
              final isSel = _selectedFeatures[f]!;
              return GestureDetector(
                onTap: () => setState(() => _selectedFeatures[f] = !isSel),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSel ? AppColors.primary3 : AppColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: isSel ? AppColors.primary : AppColors.border, width: 1.5),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isSel) ...[
                        const Icon(Icons.check_rounded, size: 12, color: AppColors.primary),
                        const SizedBox(width: 4),
                      ],
                      Text(f, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: isSel ? AppColors.primary : AppColors.mid)),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),

        const SizedBox(height: 8),

        // 매칭 시작 버튼
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: AnimatedOpacity(
            opacity: allSelected ? 1.0 : 0.45,
            duration: const Duration(milliseconds: 200),
            child: ElevatedButton(
              onPressed: allSelected ? _startMatching : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                disabledBackgroundColor: AppColors.primary,
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 0,
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.auto_awesome, color: Colors.white, size: 18),
                  SizedBox(width: 8),
                  Text('AI 매칭 시작하기', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
                ],
              ),
            ),
          ),
        ),
        if (!allSelected)
          const Padding(
            padding: EdgeInsets.only(top: 8, bottom: 4),
            child: Center(child: Text('인원 · 박수 · 지역을 모두 선택해 주세요', style: TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600))),
          ),
        const SizedBox(height: 30),
      ],
    );
  }

  Widget _buildPickSection({required String label, required IconData icon, required Widget child, bool isRequired = true}) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border, width: 1.5)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppColors.primary),
              const SizedBox(width: 7),
              Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
              if (!isRequired) const Text('  선택', style: TextStyle(fontSize: 10, color: AppColors.light, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  // ── 매칭 애니메이션 화면 ─────────────────────
  Widget _buildMatchingAnimation() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // ✅ RepeatTween 대신 AnimationController 없이 반복되는 방식으로 교체
          PulsingIcon(),
          const SizedBox(height: 28),
          const Text('AI가 매칭 중이에요...', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
          const SizedBox(height: 10),
          Text('$_selectedRegion · $_selectedPeople명 · $_selectedNights박 조건 분석 중', style: const TextStyle(fontSize: 13, color: AppColors.mid, fontWeight: FontWeight.w600)),
          const SizedBox(height: 32),
          SizedBox(
            width: 220,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: const LinearProgressIndicator(
                backgroundColor: AppColors.border,
                color: AppColors.primary,
                minHeight: 6,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── 매칭 결과 화면 ────────────────────────────
  Widget _buildResultView() {
    final features = _selectedFeatures.entries.where((e) => e.value).map((e) => e.key).toList();
    return ListView(
      physics: const BouncingScrollPhysics(),
      children: [
        // 결과 헤더
        Container(
          margin: const EdgeInsets.all(18),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [AppColors.primary, AppColors.primary2], begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.auto_awesome, color: Colors.white, size: 16),
                  const SizedBox(width: 6),
                  Text('$_selectedPeople명 · $_selectedNights박 · $_selectedRegion 매칭 완료!',
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                ],
              ),
              const SizedBox(height: 10),
              const Text('딱 맞는 서비스를\n3가지 찾았어요 ✨', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900, height: 1.25)),
              if (features.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: features.map((f) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(color: Colors.white.withAlpha(51), borderRadius: BorderRadius.circular(20)),
                    child: Text(f, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                  )).toList(),
                ),
              ],
            ],
          ),
        ),

        // ✅ 추천 카드 3장 — 선택 조건 기반 필터링 (🔄 실제: AI 매칭 API 결과로 교체)
        Builder(builder: (ctx) {
          final people = _selectedPeople ?? 20;
          final nights = _selectedNights ?? 1;
          final region = _selectedRegion ?? '';
          final features = _selectedFeatures.entries.where((e) => e.value).map((e) => e.key).toList();

          // 카테고리 우선순위 — 인원 수 기반
          final catPriority = people >= 40
              ? ['숙소', '버스', '케이터링']
              : people >= 20
                  ? ['숙소', '버스', '장비']
                  : ['숙소', '액티비티', '포토'];

          // 지역 키워드 매핑
          const regionKeywords = {
            '강원도': ['강원', '춘천', '가평', '인제'],
            '경기도': ['경기', '가평', '양평'],
            '충청도': ['충청', '단양'],
            '전라도': ['전라', '전북', '전남'],
            '경상도': ['경상', '경남', '경북'],
            '제주도': ['제주', '서귀포'],
          };
          final regionKws = (regionKeywords[region] ?? [region.replaceAll('도', '')]).cast<String>();

          final scored = kServices.map((s) {
            int score = 0;
            // 카테고리 우선순위
            if (catPriority.take(1).contains(s.category)) { score += 35; }
            else if (catPriority.take(2).contains(s.category)) { score += 22; }
            else if (catPriority.contains(s.category)) { score += 12; }
            // 지역 매칭
            if (regionKws.any((kw) => s.location.contains(kw))) { score += 25; }
            else if (s.location.contains('전국')) { score += 10; }
            // 선택 시설 매칭
            for (final f in features) {
              if (s.chips.any((c) => c.contains(f)) || s.highlights.any((h) => h.contains(f))) { score += 8; }
            }
            // 리뷰 기반 인기도
            final rc = int.tryParse(s.reviewCount) ?? 0;
            score += (rc / 15).round().clamp(0, 12);
            return (s, score);
          }).toList()
            ..sort((a, b) => b.$2.compareTo(a.$2));

          final top3 = scored.take(3).map((e) => e.$1).toList();
          final colors = [AppColors.primary, AppColors.green, AppColors.blue];

          String reasonFor(ServiceItem s, int idx) {
            final matchRegion = regionKws.any((kw) => s.location.contains(kw));
            final matchFeature = features.isNotEmpty && features.any((f) => s.chips.any((c) => c.contains(f)));
            if (idx == 0) {
              if (matchRegion && matchFeature) return 'AI 분석: $region 지역 + ${features.first} 조건 최적 매칭';
              if (matchRegion) return 'AI 분석: $region 지역 서비스 중 $people명 조건 최적';
              return 'AI 분석: $people명 $nights박 조건과 96% 일치';
            }
            if (matchRegion) return 'AI 분석: $region 지역 인기 서비스 (리뷰 ${s.reviewCount}개)';
            if (s.location.contains('전국')) return 'AI 분석: 전국 출장 가능, 어디서든 이용 가능';
            return 'AI 분석: 리뷰 평점 ${s.score}점 · 만족도 상위 ${8 + idx * 4}%';
          }

          return Column(
            children: List.generate(top3.length, (i) {
              final s = top3[i];
              final basePrice = int.tryParse(s.price.replaceAll(RegExp(r'[^\d]'), '')) ?? 150000;
              final totalPrice = s.category == '숙소' ? basePrice * nights
                  : (s.category == '케이터링' || s.category == '액티비티') ? basePrice * people
                  : basePrice;
              final formatted = totalPrice.toString().replaceAllMapped(
                RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');
              final priceLabel = s.category == '숙소'
                  ? '₩$formatted ($nights박 기준)'
                  : (s.category == '케이터링' || s.category == '액티비티')
                      ? '₩$formatted ($people명 기준)'
                      : '₩$formatted';
              return _buildResultCard(
                rank: i + 1,
                title: s.title,
                subtitle: '${s.location} · $people명 · $nights박',
                price: priceLabel,
                score: s.score,
                reason: reasonFor(s, i),
                color: colors[i],
                serviceId: s.id,
              );
            }),
          );
        }),

        const SizedBox(height: 16),

        // 하단 버튼 2개
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() { _showResult = false; _selectedPeople = null; _selectedNights = null; _selectedRegion = null; _selectedFeatures.updateAll((_, _) => false); }),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    side: const BorderSide(color: AppColors.border, width: 1.5),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('다시 매칭', style: TextStyle(color: AppColors.mid, fontSize: 13, fontWeight: FontWeight.w700)),
                ),
              ),
              if (widget.onNavigateToSearch != null) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: widget.onNavigateToSearch,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      backgroundColor: AppColors.primary3,
                      foregroundColor: AppColors.primary,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.search_rounded, size: 16),
                        SizedBox(width: 6),
                        Text('전체 탐색', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 30),
      ],
    );
  }

  Widget _buildResultCard({required int rank, required String title, required String subtitle, required String price, required String score, required String reason, required Color color, String serviceId = ''}) {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 0, 18, 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: rank == 1 ? color.withAlpha(102) : AppColors.border, width: rank == 1 ? 2 : 1.5),
      ),
      child: Column(
        children: [
          // 상단 컬러 배너
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: color.withAlpha(26),
              borderRadius: const BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16)),
            ),
            child: Row(
              children: [
                Hero(
                  tag: 'aipick_${serviceId.isNotEmpty ? serviceId : 'rank$rank'}', // ✅ 탐색 Hero와 분리
                  child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
                  child: Center(child: Text('$rank', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900))),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark))),
                Row(
                  children: [
                    const Icon(Icons.star_rounded, size: 13, color: AppColors.yellow),
                    const SizedBox(width: 2),
                    Text(score, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(subtitle, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600, height: 1.4)),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: color.withAlpha(26), borderRadius: BorderRadius.circular(10)),
                  child: Row(
                    children: [
                      Icon(Icons.lightbulb_outline_rounded, size: 13, color: color),
                      const SizedBox(width: 6),
                      Expanded(child: Text(reason, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w700))),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    // ✅ 찜 버튼 — ValueNotifier 전파
                    if (serviceId.isNotEmpty)
                      ValueListenableBuilder<Set<String>>(
                        valueListenable: wishedServiceIds,
                        builder: (_, wished, _) {
                          final isW = wished.contains(serviceId);
                          return GestureDetector(
                            onTap: () {
                              final next = Set<String>.from(wishedServiceIds.value);
                              if (isW) { next.remove(serviceId); ApiService.removeWish(serviceId); }
                              else { next.add(serviceId); ApiService.addWish(serviceId); }
                              wishedServiceIds.value = next;
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              width: 38, height: 38,
                              margin: const EdgeInsets.only(right: 8),
                              decoration: BoxDecoration(
                                color: isW ? AppColors.primary3 : AppColors.bg,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: isW ? AppColors.primary : AppColors.border, width: 1.5),
                              ),
                              child: Icon(
                                isW ? Icons.bookmark : Icons.bookmark_border_rounded,
                                color: isW ? AppColors.primary : AppColors.light,
                                size: 18,
                              ),
                            ),
                          );
                        },
                      ),
                    Text(price, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.primary)),
                    const Spacer(),
                    ElevatedButton(
                      onPressed: () {
                        // ✅ serviceId 기반으로 정확한 서비스 찾기
                        // ✅ serviceId 기반 정확한 매칭
                        final target = kServices
                            .where((s) => s.id == serviceId)
                            .firstOrNull;
                        if (target != null) {
                          setState(() => _selectedDetail = target);
                          return;
                        }
                        // fallback: rank 기반 (serviceId 매칭 실패 시)
                        final byRank = kServices.toList();
                        final fallback = byRank.length > rank - 1 ? byRank[rank - 1] : byRank.first;
                        setState(() => _selectedDetail = fallback);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: color,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text('상세 보기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════
// 3. 마이페이지 (MyPage) — 신규 추가
// ════════════════════════════════════════════════
// ── 프로필 수정 바텀시트 — controller 자체 관리 ──
