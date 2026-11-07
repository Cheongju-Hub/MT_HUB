import 'package:flutter/material.dart';

class AppTextStyles {
  AppTextStyles._();

  static const label    = TextStyle(fontSize: 12, color: AppColors.mid,   fontWeight: FontWeight.w600);
  static const caption  = TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600);
  static const badge    = TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w900);
  static const body     = TextStyle(fontSize: 13, color: AppColors.dark,  fontWeight: FontWeight.w600);
  static const bodyBold = TextStyle(fontSize: 13, color: AppColors.dark,  fontWeight: FontWeight.w800);
  static const title    = TextStyle(fontSize: 15, color: AppColors.dark,  fontWeight: FontWeight.w900);
  static const heading  = TextStyle(fontSize: 17, color: AppColors.dark,  fontWeight: FontWeight.w900);
  static const price    = TextStyle(fontSize: 14, color: AppColors.primary, fontWeight: FontWeight.w900);
}

// ════════════════════════════════════════════════
// AppStyles — 공통 BoxDecoration / 패턴
// ════════════════════════════════════════════════
class AppStyles {
  AppStyles._();

  static BoxDecoration card({double radius = 18}) => BoxDecoration(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: AppColors.border, width: 1.5),
  );

  static BoxDecoration chip({Color? bg, double radius = 20}) => BoxDecoration(
    color: bg ?? AppColors.bg,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: AppColors.border, width: 1.5),
  );

  static BoxDecoration badge({Color? color, double radius = 8}) => BoxDecoration(
    color: color ?? AppColors.primary3,
    borderRadius: BorderRadius.circular(radius),
  );

  static BoxDecoration input({bool isError = false, bool isFocused = false}) => BoxDecoration(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(
      color: isError ? AppColors.orange : isFocused ? AppColors.primary : AppColors.border,
      width: (isError || isFocused) ? 2.0 : 1.5,
    ),
  );
}

class AppColors {
  static const primary      = Color(0xFF2B50FF);
  static const primary2     = Color(0xFF7D95FF);
  static const primary3     = Color(0xFFE9EDFF);
  static const primaryLight = Color(0xFFC7D2FF); // 헤더 연보라 텍스트
  static const green        = Color(0xFF12B07B);
  static const green2       = Color(0xFF00CEC9); // 온보딩 2번 그라디언트
  static const green3       = Color(0xFFE3F8F0);
  static const orange       = Color(0xFFFF5A36);
  static const orangeBg     = Color(0xFFFFEEE8); // 예약 아이콘 배경
  static const grayBg       = Color(0xFFECEFF4); // 탑바 아이콘 회색 배경
  static const errorBg      = Color(0xFFFFF0F0); // 입력 필드 오류 배경
  static const blue         = Color(0xFF2B7BFF);
  static const blue2        = Color(0xFF74B9FF);
  static const blue3        = Color(0xFFE8F1FF);
  static const blueDeep     = Color(0xFF0C447C); // 견적서 딥 블루
  static const teal         = Color(0xFF4ECDC4); // 홈 헤더 장식 원
  static const purple2      = Color(0xFF7B5CFA); // 그라디언트 중간
  static const purple3      = Color(0xFF7B5CFA); // AI픽 헤더
  static const dark         = Color(0xFF1E2430);
  static const mid          = Color(0xFF626B7A);
  static const light        = Color(0xFF7E8796); // 흰 배경에서 읽히도록 대비를 높인 값
  static const surface      = Color(0xFFFFFFFF);
  static const border       = Color(0xFFE4E8F0);
  static const bg           = Color(0xFFF4F6FA);
  static const pink         = Color(0xFFF0508C);
  static const yellow       = Color(0xFFFDCB6E);
  static const yellowBg     = Color(0xFFFFFBE6); // 리뷰 아이콘 배경
  static const kakao        = Color(0xFFFEE500);
  static const kakaoText    = Color(0xFF3A1D1D);
  static const successGreen = Color(0xFF00664F);
}

// ✅ Color extension — withAlpha 반복 제거
extension ColorX on Color {
  Color get a04 => withAlpha((0.04 * 255).toInt());
  Color get a05 => withAlpha((0.05 * 255).toInt());
  Color get a06 => withAlpha((0.06 * 255).toInt());
  Color get a08 => withAlpha((0.08 * 255).toInt());
  Color get a09 => withAlpha((0.09 * 255).toInt());
  Color get a10 => withAlpha((0.10 * 255).toInt());
  Color get a12 => withAlpha((0.12 * 255).toInt());
  Color get a15 => withAlpha((0.15 * 255).toInt());
  Color get a18 => withAlpha((0.18 * 255).toInt());
  Color get a20 => withAlpha((0.20 * 255).toInt());
  Color get a30 => withAlpha((0.30 * 255).toInt());
  Color get a40 => withAlpha((0.40 * 255).toInt());
  Color get a50 => withAlpha((0.50 * 255).toInt());
  Color get a55 => withAlpha((0.55 * 255).toInt());
  Color get a60 => withAlpha((0.60 * 255).toInt());
  Color get a75 => withAlpha((0.75 * 255).toInt());
  Color get a80 => withAlpha((0.80 * 255).toInt());
  Color get a85 => withAlpha((0.85 * 255).toInt());
  Color get a90 => withAlpha((0.90 * 255).toInt());
  Color get a94 => withAlpha((0.94 * 255).toInt());
}

// ════════════════════════════════════════════════
