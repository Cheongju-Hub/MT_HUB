import 'package:flutter/material.dart';
import '../core/theme.dart';

// ✅ 천 단위 콤마 포맷 — 여러 화면에서 중복 구현되던 걸 공통화
String formatWon(int v) {
  final s = v.toString();
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return buf.toString();
}

// ✅ 간이 결제 확인 다이얼로그 — 🔄 실제 PG 연동 시 결제 위젯으로 교체
// 여러 화면(서비스 예약, 예약 내역)에서 동일하게 사용되던 다이얼로그를 공통화
Future<bool?> showPaymentConfirmDialog(BuildContext context, {required String summary, required int price}) {
  return showDialog<bool>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('결제 확인', style: TextStyle(fontWeight: FontWeight.w900)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(summary, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark)),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('결제 금액', style: TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
              Text('₩${formatWon(price)}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.primary)),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(10)),
            child: const Text('실제 결제가 이루어지지 않는 테스트용 간편결제예요.', style: TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogCtx, false), child: const Text('취소', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700))),
        ElevatedButton(
          onPressed: () => Navigator.pop(dialogCtx, true),
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          child: const Text('결제하기', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
        ),
      ],
    ),
  );
}

class ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;
  const ErrorView({super.key, required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72, height: 72,
              decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.border, width: 1.5)),
              child: const Icon(Icons.wifi_off_rounded, size: 32, color: AppColors.light),
            ),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark)),
            const SizedBox(height: 6),
            const Text('잠시 후 다시 시도해주세요', style: TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
            if (onRetry != null) ...[
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: onRetry,
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                child: const Text('다시 시도', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class SkeletonBox extends StatefulWidget {
  final double width;
  final double height;
  final double radius;
  const SkeletonBox({super.key, required this.width, required this.height, this.radius = 8});

  @override
  State<SkeletonBox> createState() => SkeletonBoxState();
}
class SkeletonBoxState extends State<SkeletonBox> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
    _anim = Tween<double>(begin: 0.3, end: 0.7).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _anim,
    builder: (_, _) => Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        color: AppColors.border.withValues(alpha: _anim.value),
        borderRadius: BorderRadius.circular(widget.radius),
      ),
    ),
  );
}

// 서비스 카드 스켈레톤
class ServiceCardSkeleton extends StatelessWidget {
  const ServiceCardSkeleton({super.key});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border, width: 1.5)),
    child: Row(
      children: [
        SkeletonBox(width: 88, height: 88, radius: 14),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(width: 140, height: 14),
              const SizedBox(height: 8),
              SkeletonBox(width: 100, height: 11),
              const SizedBox(height: 8),
              Row(children: [SkeletonBox(width: 60, height: 22, radius: 20), const SizedBox(width: 6), SkeletonBox(width: 60, height: 22, radius: 20)]),
              const SizedBox(height: 8),
              SkeletonBox(width: 80, height: 14),
            ],
          ),
        ),
      ],
    ),
  );
}



class SlideRoute<T> extends PageRouteBuilder<T> {
  final Widget page;
  SlideRoute({required this.page})
      : super(
          pageBuilder: (_, _, _) => page,
          transitionDuration: const Duration(milliseconds: 280),
          reverseTransitionDuration: const Duration(milliseconds: 240),
          transitionsBuilder: (_, animation, _, child) {
            final tween = Tween(
              begin: const Offset(1.0, 0.0),
              end: Offset.zero,
            ).chain(CurveTween(curve: Curves.easeOutCubic));
            return SlideTransition(
              position: animation.drive(tween),
              child: child,
            );
          },
        );
}

class SocialIconBtn extends StatefulWidget {
  final String assetPath;
  final Color shadowColor;
  final String label;
  final VoidCallback? onTap;
  // iconScale: 1.0 = PNG가 원형 꽉 채움 (네이버), 0.72 = 패딩 있게 (카카오)
  // bgColor: 구글처럼 투명/검정 배경 PNG일 때 흰 배경 지정
  final double iconScale;
  final Color? bgColor;
  const SocialIconBtn({
    required this.assetPath,
    required this.shadowColor,
    required this.label,
    super.key,
    this.onTap,
    this.iconScale = 1.0,
    this.bgColor,
  });
  @override
  State<SocialIconBtn> createState() => SocialIconBtnState();
}

class SocialIconBtnState extends State<SocialIconBtn> {
  bool _pressed = false;
  @override
  Widget build(BuildContext context) {
    final double size = 64;
    final double imgSize = size * widget.iconScale;

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) { setState(() => _pressed = false); widget.onTap?.call(); },
      onTapCancel: () => setState(() => _pressed = false),
      child: Column(
        children: [
          AnimatedScale(
            scale: _pressed ? 0.90 : 1.0,
            duration: const Duration(milliseconds: 100),
            curve: Curves.easeOut,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: widget.bgColor,
                shape: BoxShape.circle,
                border: widget.bgColor == Colors.white
                    ? Border.all(color: AppColors.border, width: 1.5)
                    : null,
                boxShadow: [
                  BoxShadow(
                    color: widget.shadowColor.withAlpha(_pressed ? 50 : 90),
                    blurRadius: _pressed ? 6 : 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: widget.iconScale == 1.0
                  // 네이버: ClipOval로 꽉 채움
                  ? ClipOval(
                      child: Image.asset(
                        widget.assetPath, width: size, height: size, fit: BoxFit.cover,
                        errorBuilder: (ctx, err, stack) => Icon(Icons.login_rounded, size: size * 0.5, color: widget.shadowColor),
                      ),
                    )
                  // 카카오/구글: 중앙 배치, 패딩으로 여백
                  : Center(
                      child: Image.asset(
                        widget.assetPath, width: imgSize, height: imgSize, fit: BoxFit.contain,
                        errorBuilder: (ctx, err, stack) => Icon(Icons.login_rounded, size: imgSize * 0.7, color: widget.shadowColor),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 9),
          Text(widget.label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.mid, letterSpacing: -0.2)),
        ],
      ),
    );
  }
}

class PulsingIcon extends StatefulWidget {
  const PulsingIcon({super.key});
  @override
  State<PulsingIcon> createState() => _PulsingIconState();
}

class _PulsingIconState extends State<PulsingIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
    _scale = Tween<double>(begin: 0.88, end: 1.08).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: Container(
        width: 100,
        height: 100,
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [AppColors.primary, AppColors.primary2]),
          borderRadius: BorderRadius.circular(30),
          boxShadow: [BoxShadow(color: AppColors.primary.withAlpha(76), blurRadius: 24, offset: const Offset(0, 8))],
        ),
        child: const Icon(Icons.auto_awesome, color: Colors.white, size: 48),
      ),
    );
  }
}
