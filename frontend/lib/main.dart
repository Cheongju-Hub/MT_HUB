import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/theme.dart';
import 'models/user_session.dart';
import 'services/api_service.dart';
import 'screens/onboarding_screen.dart';
import 'screens/login_screen.dart';
import 'screens/main_navigation.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  _hasSeenOnboarding = prefs.getBool('hasSeenOnboarding') ?? false;
  final savedName  = prefs.getString('session_name');
  final savedEmail = prefs.getString('session_email');
  final savedToken = prefs.getString('session_token');
  final savedUserId = prefs.getInt('session_user_id');
  if (savedToken != null && savedEmail != null) {
    UserSession.instance.setUser(
      name:  savedName ?? '',
      email: savedEmail,
      token: savedToken,
      userId: savedUserId,
    );
  }

  // ✅ 토큰 만료(401) 감지 시 어디서든 로그인 화면으로 강제 이동
  ApiService.onSessionExpired = () {
    final nav = rootNavigatorKey.currentState;
    if (nav == null) return;
    nav.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
    ScaffoldMessenger.of(nav.context).showSnackBar(const SnackBar(
      content: Text('로그인 세션이 만료됐어요. 다시 로그인해주세요.'),
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.orange,
      duration: Duration(seconds: 3),
    ));
  };

  runApp(const CheongjuHubApp());
}

bool _hasSeenOnboarding = false;

// ✅ 세션 만료(401) 시 어디서든 로그인 화면으로 강제 이동시키기 위한 전역 키
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

class CheongjuHubApp extends StatelessWidget {
  const CheongjuHubApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: rootNavigatorKey,
      title: '청주 HUB',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'Noto Sans KR',
        scaffoldBackgroundColor: AppColors.bg,
        primaryColor: AppColors.primary,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          primary:   AppColors.primary,
          surface:   Colors.white,
        ),
        sliderTheme: SliderThemeData(
          thumbColor:          AppColors.primary,
          activeTrackColor:    AppColors.primary,
          inactiveTrackColor:  AppColors.border,
          overlayColor:        AppColors.primary.withAlpha(26),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ),
      home: UserSession.instance.token != null
          ? const MainNavigationScreen()
          : _hasSeenOnboarding
              ? const LoginScreen()
              : const OnboardingScreen(),
    );
  }
}
