import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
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
      // 웹(전시 노트북)에서는 마우스로 끌어도 목록이 안 움직였다 — 휠은 세로만이라 지역·종류 칩, 키워드, 사진 넘기기 같은
      // 가로 줄 뒤쪽에 닿을 방법이 없었다. 폰처럼 마우스·트랙패드로 끌어서 넘기게 한다(폰은 원래 터치라 그대로)
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad, PointerDeviceKind.stylus},
      ),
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
        // 기간 달력 머리글("11월 20일 – 11월 21일")이 기본 큰 글씨(32)라 작은 폰·큰 글씨에서 끝 날짜가 "11…"로 잘렸다
        datePickerTheme: const DatePickerThemeData(
          rangePickerHeaderHeadlineStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          headerHeadlineStyle: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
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
        // 노트북·프로젝터처럼 넓고 높으면 폰 모양(둥근 모서리)으로 띄우고 왼쪽에 서비스 소개를 둔다 —
        // 발표 화면에서 회색 빈 공간 가운데 앱만 떠 있어 미완성처럼 보였다
        final wide = mq.size.width >= 1100;
        final framed = mq.size.height >= 760;
        final phoneHeight = framed ? mq.size.height - 48 : mq.size.height;
        final phone = Container(
          width: width,
          height: phoneHeight,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: framed ? BorderRadius.circular(32) : null,
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 40, offset: Offset(0, 16))],
          ),
          child: MediaQuery(data: mq.copyWith(size: Size(width, phoneHeight)), child: child),
        );
        return DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFEEF1FF), Color(0xFFE6E9F0)]),
          ),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (wide) ...[
                  const _WebIntro(),
                  const SizedBox(width: 72),
                ],
                phone,
              ],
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

/// 넓은 웹 화면 왼쪽의 서비스 소개 — 발표·전시 화면에서 앱 옆 빈자리를 채운다(앱 밖이라 눌러도 아무 일 없다)
class _WebIntro extends StatelessWidget {
  const _WebIntro();

  static const _steps = [
    (Icons.edit_note_rounded, '조건만 올리면', '날짜·인원·예산을 적으면 끝'),
    (Icons.local_offer_rounded, '사장님이 먼저 제안', '여러 곳의 가격을 한 번에 비교'),
    (Icons.verified_rounded, '골라서 수락·결제', '채팅으로 조율하고 앱에서 결제까지'),
  ];

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: MediaQuery.withNoTextScaling(
        child: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text.rich(TextSpan(children: [
                TextSpan(text: 'SPACE ', style: TextStyle(color: AppColors.primary)),
                TextSpan(text: 'HUB', style: TextStyle(color: AppColors.dark)),
              ]), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: -0.5)),
              const SizedBox(height: 28),
              const Text('단체 모임 준비,\n이제 받아만 보세요',
                  style: TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: AppColors.dark, height: 1.25, letterSpacing: -1.5)),
              const SizedBox(height: 14),
              const Text('펜션·식당·전세버스·워크숍·파티룸\n조건을 올리면 사장님들이 먼저 가격을 보내요',
                  style: TextStyle(fontSize: 16, color: AppColors.mid, height: 1.6, fontWeight: FontWeight.w500)),
              const SizedBox(height: 36),
              for (final (icon, title, sub) in _steps)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(children: [
                    Container(
                      width: 48, height: 48,
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
                          boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 4))]),
                      child: Icon(icon, color: AppColors.primary, size: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
                        const SizedBox(height: 2),
                        Text(sub, style: const TextStyle(fontSize: 13, color: AppColors.mid, fontWeight: FontWeight.w500)),
                      ]),
                    ),
                  ]),
                ),
              // 전시 관람객 절반은 사장님 모드를 본다 — 소개가 손님 쪽만 있어 사장님 입장에서 무엇을 하는지 몰랐다
              const SizedBox(height: 12),
              const Text.rich(TextSpan(children: [
                TextSpan(text: '사장님이라면  ', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w900)),
                TextSpan(text: '맞는 요청을 골라 먼저 견적을 보내요'),
              ]), style: TextStyle(fontSize: 14, color: AppColors.mid, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}
