import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/theme.dart';
import 'models/user_session.dart';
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
  if (savedToken != null && savedEmail != null) {
    UserSession.instance.setUser(
      name:  savedName ?? '',
      email: savedEmail,
      token: savedToken,
    );
  }

  runApp(const MtHubApp());
}

bool _hasSeenOnboarding = false;

class MtHubApp extends StatelessWidget {
  const MtHubApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MT Hub',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'Nunito',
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
