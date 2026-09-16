import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import '../core/theme.dart';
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
      emoji: '🏕️',
      title: 'MT, 이제 조건 먼저\n올리세요',
      subtitle: '숙소·버스·장비까지\n호스트가 직접 견적을 보내드려요',
      gradient: [AppColors.primary, AppColors.purple2],
    ),
    _OnboardPage(
      emoji: '⚡',
      title: '평균 2시간 이내\n첫 견적 도착',
      subtitle: '조건에 맞는 호스트들이\n경쟁적으로 최적 가격을 제안해요',
      gradient: [Color(0xFF00B894), AppColors.green2],
    ),
    _OnboardPage(
      emoji: '✨',
      title: 'AI가 딱 맞는\n서비스를 추천해요',
      subtitle: '인원·지역·예산을 입력하면\nAI가 최적 서비스를 골라드려요',
      gradient: [Color(0xFF0984E3), AppColors.blue2],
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

  void _goNext() async {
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
          PageView(
            controller: _pageCtrl,
            onPageChanged: (i) => setState(() => _currentPage = i),
            children: _pages,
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
                      onTap: () => _pageCtrl.animateToPage(i,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeInOut,
                      ),
                      child: AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: _currentPage == i ? 24 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: _currentPage == i ? AppColors.primary : AppColors.border,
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
                      minimumSize: const Size.fromHeight(54),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    child: Text(
                      _currentPage == _pages.length - 1 ? '시작하기 🚀' : '다음',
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
                      child: const Text('건너뛰기', style: TextStyle(color: AppColors.light, fontWeight: FontWeight.w600)),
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
  final String emoji, title, subtitle;
  final List<Color> gradient;
  const _OnboardPage({required this.emoji, required this.title, required this.subtitle, required this.gradient});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: gradient),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 60, 32, 200),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 80, height: 80,
                decoration: BoxDecoration(color: Colors.white.withAlpha(51), borderRadius: BorderRadius.circular(24)),
                child: Center(child: Text(emoji, style: const TextStyle(fontSize: 40))),
              ),
              const SizedBox(height: 32),
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900, height: 1.2, letterSpacing: -1)),
              const SizedBox(height: 16),
              Text(subtitle, style: TextStyle(color: Colors.white.withAlpha(204), fontSize: 16, height: 1.6, fontWeight: FontWeight.w500)),
            ],
          ),
        ),
      ),
    );
  }
}

// ── 로그인 화면 ────────────────────────────────
