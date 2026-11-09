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
    ),
    _OnboardPage(
      icon: Icons.local_offer_rounded,
      title: '사장님이 먼저\n가격을 제안해요',
      subtitle: '여러 사장님이 내 조건에 맞춰\n가격을 불러줘요',
      gradient: [AppColors.primary, AppColors.purple2],
    ),
    _OnboardPage(
      icon: Icons.handshake_rounded,
      title: '가장 좋은 제안만\n골라서 수락하세요',
      subtitle: '최저가부터 비교하고\n채팅으로 바로 조율해요',
      gradient: [AppColors.primary, AppColors.purple2],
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
  const _OnboardPage({required this.icon, required this.title, required this.subtitle, required this.gradient});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: gradient),
      ),
      child: SafeArea(
        // 아래 200은 점·버튼 자리. 작은 폰 + 큰 글씨에서는 글이 그 자리까지 넘쳐(18px) 위 여백을 줄이고 넘치면 스크롤한다
        child: LayoutBuilder(builder: (context, c) => Padding(
          padding: EdgeInsets.fromLTRB(32, c.maxHeight < 700 ? 28 : 60, 32, 200),
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 80, height: 80,
                decoration: BoxDecoration(color: Colors.white.withAlpha(51), borderRadius: BorderRadius.circular(24)),
                child: Center(child: Icon(icon, size: 44, color: Colors.white)),
              ),
              const SizedBox(height: 32),
              Text(keepWords(title), style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900, height: 1.2, letterSpacing: -1)),
              const SizedBox(height: 16),
              Text(keepWords(subtitle), style: TextStyle(color: Colors.white.withAlpha(204), fontSize: 16, height: 1.6, fontWeight: FontWeight.w500)),
            ],
          ),
          ),
        )),
      ),
    );
  }
}

// ── 로그인 화면 ────────────────────────────────
