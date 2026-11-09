import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import '../core/theme.dart';
import '../core/korean_text.dart';
import 'login_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageCtrl = PageController();
  int _currentPage = 0;
  Timer? _autoTimer;

  final _pages = const [
    _OnboardPage(
      icon: Icons.edit_note_rounded,
      title: '조건만 올리세요\n찾아다닐 필요 없어요',
      subtitle: '인원·날짜·예산만 적으면 끝\n펜션, 식당, 전세버스, 워크숍, 파티룸',
      gradient: [AppColors.primary, AppColors.purple2],
      visual: 0,
    ),
    _OnboardPage(
      icon: Icons.local_offer_rounded,
      title: '사장님이 먼저\n가격을 제안해요',
      subtitle: '여러 사장님이 내 조건에 맞춰\n가격을 불러줘요',
      gradient: [AppColors.primary, AppColors.purple2],
      visual: 1,
    ),
    _OnboardPage(
      icon: Icons.handshake_rounded,
      title: '가장 좋은 제안만\n골라서 수락하세요',
      subtitle: '최저가부터 비교하고\n채팅으로 바로 조율해요',
      gradient: [AppColors.primary, AppColors.purple2],
      visual: 2,
    ),
  ];

  @override
  void initState() {
    super.initState();
    // ✅ 3초마다 자동 슬라이드
    _autoTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted) return;
      if (_currentPage < _pages.length - 1) {
        _pageCtrl.nextPage(
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeInOut,
        );
      } else {
        _autoTimer?.cancel();
      }
    });
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _pageCtrl.dispose();
    super.dispose();
  }

  /// 사용자가 직접 넘기기 시작하면 자동 슬라이드는 멈춘다 — 버튼을 누른 직후 타이머까지 겹쳐 한 장을 건너뛰던 문제
  void _stopAuto() {
    _autoTimer?.cancel();
    _autoTimer = null;
  }

  void _goNext() async {
    _stopAuto();
    if (_currentPage < _pages.length - 1) {
      _pageCtrl.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    } else {
      // ✅ SharedPreferences에 영구 저장
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('hasSeenOnboarding', true);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false, // ✅ Android 뒤로가기로 온보딩 탈출 방지
      child: Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        children: [
          NotificationListener<ScrollStartNotification>(
            onNotification: (n) {
              if (n.dragDetails != null) _stopAuto(); // 손가락으로 넘길 때만 (자동 슬라이드는 dragDetails 없음)
              return false;
            },
            child: PageView(
              controller: _pageCtrl,
              onPageChanged: (i) => setState(() => _currentPage = i),
              children: _pages,
            ),
          ),
          // 하단 컨트롤
          Positioned(
            bottom: 0, left: 0, right: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 48),
              child: Column(
                children: [
                  // 페이지 인디케이터
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_pages.length, (i) => GestureDetector(
                      onTap: () {
                        _stopAuto();
                        _pageCtrl.animateToPage(i,
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                        );
                      },
                      child: AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: _currentPage == i ? 24 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: _currentPage == i ? Colors.white : Colors.white.withAlpha(90),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      ), // AnimatedContainer
                    )), // GestureDetector
                  ),
                  const SizedBox(height: 28),
                  // 다음/시작 버튼
                  ElevatedButton(
                    onPressed: _goNext,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white, // 파란 배경에서 버튼이 또렷하게
                      foregroundColor: AppColors.primary,
                      minimumSize: const Size.fromHeight(54),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    child: Text(
                      _currentPage == _pages.length - 1 ? '시작하기' : '다음',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                    ),
                  ),
                  // 건너뛰기
                  if (_currentPage < _pages.length - 1)
                    TextButton(
                      onPressed: () async {
                        // ✅ SharedPreferences에 영구 저장
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setBool('hasSeenOnboarding', true);
                        if (!context.mounted) return; // ✅ 추가
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(builder: (_) => const LoginScreen()),
                        );
                      },
                      child: Text('건너뛰기', style: TextStyle(color: Colors.white.withAlpha(217), fontWeight: FontWeight.w600)),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      ), // Scaffold
    ); // PopScope
  }
}

class _OnboardPage extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final List<Color> gradient;
  /// 0: 요청서, 1: 도착한 제안들, 2: 수락 — 글만 있던 파란 화면 아래가 텅 비어, 실제 앱 화면을 작게 미리 보여 준다
  final int visual;
  const _OnboardPage({required this.icon, required this.title, required this.subtitle, required this.gradient, required this.visual});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: gradient),
      ),
      child: SafeArea(
        // 아래 200은 점·버튼 자리. 그림은 남는 자리에 맞춰 줄어든다(작은 폰·큰 글씨에서도 넘치지 않게)
        child: LayoutBuilder(builder: (context, c) => Padding(
          padding: EdgeInsets.fromLTRB(32, c.maxHeight < 700 ? 24 : 48, 32, 190),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 56, height: 56,
                decoration: BoxDecoration(color: Colors.white.withAlpha(51), borderRadius: BorderRadius.circular(18)),
                child: Center(child: Icon(icon, size: 30, color: Colors.white)),
              ),
              const SizedBox(height: 22),
              Text(keepWords(title), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900, height: 1.2, letterSpacing: -1)),
              const SizedBox(height: 12),
              Text(keepWords(subtitle), style: TextStyle(color: Colors.white.withAlpha(204), fontSize: 15, height: 1.55, fontWeight: FontWeight.w500)),
              const SizedBox(height: 20),
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    // 넘겨서 이 장이 보일 때 그림이 아래에서 올라온다
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 650),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 28), child: child)),
                      child: MediaQuery.withNoTextScaling(child: switch (visual) {
                        0 => const _RequestPreview(),
                        1 => const _OffersPreview(),
                        _ => const _AcceptPreview(),
                      }),
                    ),
                  ),
                ),
              ),
            ],
          ),
        )),
      ),
    );
  }
}

// ── 온보딩 그림: 실제 화면을 닮은 작은 카드들 (그림이라 글자 크기 설정과 상관없이 같은 크기) ──
const _cardShadow = [BoxShadow(color: Color(0x33000000), blurRadius: 24, offset: Offset(0, 10))];

Widget _chip(String text, {Color bg = const Color(0xFFEFF2FF), Color fg = AppColors.primary}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: fg)),
    );

/// 1장: 조건만 올리면 — 요청서 카드 하나
class _RequestPreview extends StatelessWidget {
  const _RequestPreview();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 290,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: _cardShadow),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Container(
              width: 34, height: 34,
              decoration: BoxDecoration(color: const Color(0xFFE3F8F0), borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.cabin_rounded, size: 19, color: Color(0xFF12B07B)),
            ),
            const SizedBox(width: 10),
            const Expanded(child: Text('20명 펜션 찾아요', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark))),
            _chip('모집중', bg: const Color(0xFFE3F8F0), fg: const Color(0xFF0E8F63)),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [
            _chip('11.21 · 1박'),
            _chip('20명'),
            _chip('예산 100만원'),
            _chip('바비큐'),
          ]),
          const SizedBox(height: 14),
          Container(
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: const Color(0xFF12B07B), borderRadius: BorderRadius.circular(12)),
            child: const Text('사장님들께 제안 요청하기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

/// 2장: 사장님이 먼저 — 사진과 가격이 있는 제안 카드 세 장이 겹쳐 쌓인다
class _OffersPreview extends StatelessWidget {
  const _OffersPreview();

  static const _offers = [
    ('대청호스테이', '₩950,000', 'assets/demo_photos/01.jpg', false),
    ('속리산힐링', '₩840,000', 'assets/demo_photos/02.jpg', false),
    ('의림지황토', '₩800,000', 'assets/demo_photos/03.jpg', true),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 300,
      height: 236,
      child: Stack(
        children: [
          for (var i = 0; i < _offers.length; i++)
            Positioned(
              top: i * 70.0,
              left: (2 - i) * 6.0,
              right: (2 - i) * 6.0,
              child: _offer(_offers[i]),
            ),
        ],
      ),
    );
  }

  Widget _offer((String, String, String, bool) o) {
    final (name, price, photo, best) = o;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: best ? Border.all(color: const Color(0xFF12B07B), width: 2) : null,
        boxShadow: _cardShadow,
      ),
      child: Row(children: [
        ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.asset(photo, width: 56, height: 56, fit: BoxFit.cover)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
              if (best) ...[const SizedBox(width: 6), _chip('최저가', bg: const Color(0xFFE3F8F0), fg: const Color(0xFF0E8F63))],
            ]),
            const SizedBox(height: 4),
            Text(price, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: best ? const Color(0xFF0E8F63) : AppColors.primary)),
          ]),
        ),
        const Icon(Icons.star_rounded, size: 15, color: Color(0xFFFFB800)),
        Text(best ? ' 4.5' : ' 4.7', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
      ]),
    );
  }
}

/// 3장: 골라서 수락 — 고른 제안과 "수락 완료", 다음 할 일(결제)
class _AcceptPreview extends StatelessWidget {
  const _AcceptPreview();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 290,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: _cardShadow),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.asset('assets/demo_photos/03.jpg', width: 52, height: 52, fit: BoxFit.cover)),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('의림지황토', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.dark)),
                SizedBox(height: 2),
                Text('₩800,000 · 1인 약 ₩40,000', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(color: const Color(0xFFE3F8F0), borderRadius: BorderRadius.circular(12)),
            child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.check_circle_rounded, size: 18, color: Color(0xFF0E8F63)),
              SizedBox(width: 6),
              Text('제안을 수락했어요', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0E8F63))),
            ]),
          ),
          const SizedBox(height: 8),
          Container(
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(12)),
            child: const Text('결제하러 가기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

// ── 로그인 화면 ────────────────────────────────
