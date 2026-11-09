import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/theme.dart';
import 'models/user_session.dart';
import 'services/api_service.dart';
import 'screens/onboarding_screen.dart';
import 'screens/login_screen.dart';
import 'screens/main_navigation.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 세로 고정 — 가로로 돌리면 높이가 360 남짓이라 거의 모든 화면이 넘친다(웹은 영향 없음)
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  final prefs = await SharedPreferences.getInstance();
  _hasSeenOnboarding = prefs.getBool('hasSeenOnboarding') ?? false;
  UserSession.instance.restore(prefs);

  // ✅ 토큰 만료(401) 감지 시 어디서든 로그인 화면으로 강제 이동
  ApiService.onSessionExpired = goToLoginAfterExpiry;

  runApp(const SpaceHubApp());
}

/// 세션이 만료되면 어디에 있든 로그인 화면으로 보내고 이유를 알려 준다
void goToLoginAfterExpiry() {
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
}

bool _hasSeenOnboarding = false;

// ✅ 세션 만료(401) 시 어디서든 로그인 화면으로 강제 이동시키기 위한 전역 키
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

class SpaceHubApp extends StatelessWidget {
  const SpaceHubApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: rootNavigatorKey,
      title: 'SPACE HUB',
      debugShowCheckedModeBanner: false,
      // 날짜 선택 등 기본 위젯도 한국어로
      locale: const Locale('ko', 'KR'),
      supportedLocales: const [Locale('ko', 'KR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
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
        // 확인 창(요청 마감, 예약 취소, 로그아웃 등 14곳)이 Material 기본 연보라 배경이라 앱의 흰 카드·시트와 달라 보였다
        dialogTheme: DialogThemeData(
          backgroundColor: AppColors.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
      ),
      // 웹·태블릿처럼 넓은 화면에서는 폰 화면이 가로로 늘어나 카드·버튼이 끝에서 끝까지 퍼졌다(발표 때 웹 시연).
      // 폭이 600을 넘으면 가운데 폰 폭으로 모으고, 시트·창도 그 폭 안에서 열리게 화면 크기 정보도 맞춘다. 폰은 그대로
      builder: (context, child) {
        // 글자 크기는 1.4배까지만 — 안드로이드 최대(2배)에서는 첫 화면부터 버튼이 화면 밖으로 밀렸다(QA_DEVICE=xl).
        // 1.4배면 큰 글씨 사용자에게도 충분히 크고, 1.3배까지는 모든 흐름을 검사한다(small_large)
        final outer = MediaQuery.of(context);
        final mq = outer.copyWith(textScaler: outer.textScaler.clamp(maxScaleFactor: 1.4));
        if (child == null) return const SizedBox.shrink();
        if (mq.size.width <= 600) return MediaQuery(data: mq, child: child);
        const width = 480.0;
        return ColoredBox(
          color: const Color(0xFFE6E9F0),
          child: Center(
            child: Container(
              width: width,
              clipBehavior: Clip.hardEdge,
              decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x22000000), blurRadius: 24)]),
              child: MediaQuery(data: mq.copyWith(size: Size(width, mq.size.height)), child: child),
            ),
          ),
        );
      },
      home: UserSession.instance.token != null
          ? const MainNavigationScreen()
          : _hasSeenOnboarding
              ? const LoginScreen()
              : const OnboardingScreen(),
    );
  }
}
