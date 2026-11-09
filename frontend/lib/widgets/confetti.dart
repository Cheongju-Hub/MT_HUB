import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme.dart';

/// 축하 순간(제안 수락·결제 완료)에 한 번 터지는 색종이. 화면을 가리지 않게 [child] 위에 겹쳐 그리고, 누름은 통과시킨다.
/// 1.4초 뒤 사라진다. 패키지 없이 그려서 웹·앱 어디서나 같다
class ConfettiBurst extends StatefulWidget {
  final Widget child;
  /// 터지는 지점 — 0,0이 왼쪽 위, 1,1이 오른쪽 아래 (기본: 위쪽 가운데)
  final Alignment origin;
  /// 터질 때 폰을 짧게 울린다(수락·결제 같은 큰 순간에만)
  final bool haptic;
  const ConfettiBurst({super.key, required this.child, this.origin = const Alignment(0, -0.6), this.haptic = true});

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  late final List<_Piece> _pieces;

  static const _colors = [AppColors.primary, Color(0xFFFFC94D), Color(0xFF12B07B), Color(0xFFFF7A3D), Color(0xFFF0508C), Color(0xFF7B5CFA)];

  @override
  void initState() {
    super.initState();
    final r = math.Random(7); // 늘 같은 모양 — 화면 검사(스크린샷)가 흔들리지 않게
    _pieces = List.generate(42, (i) {
      final angle = -math.pi / 2 + (r.nextDouble() - 0.5) * math.pi * 1.1; // 위쪽으로 부채꼴
      final speed = 260 + r.nextDouble() * 320;
      return _Piece(
        vx: math.cos(angle) * speed,
        vy: math.sin(angle) * speed,
        spin: (r.nextDouble() - 0.5) * 14,
        size: 5 + r.nextDouble() * 5,
        color: _colors[i % _colors.length],
        round: i % 3 == 0,
      );
    });
    // 접근성 설정에서 움직임 줄이기를 켠 사람에게는 터뜨리지 않는다
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
      if (widget.haptic) HapticFeedback.mediumImpact();
      _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, _) => _c.value == 0 || _c.value == 1
                  ? const SizedBox.shrink()
                  : CustomPaint(painter: _ConfettiPainter(_pieces, _c.value, widget.origin)),
            ),
          ),
        ),
      ],
    );
  }
}

class _Piece {
  final double vx, vy, spin, size;
  final Color color;
  final bool round;
  const _Piece({required this.vx, required this.vy, required this.spin, required this.size, required this.color, required this.round});
}

class _ConfettiPainter extends CustomPainter {
  final List<_Piece> pieces;
  final double t; // 0~1
  final Alignment origin;
  _ConfettiPainter(this.pieces, this.t, this.origin);

  @override
  void paint(Canvas canvas, Size size) {
    final o = origin.alongSize(size);
    final secs = t * 1.4;
    final fade = t < 0.7 ? 1.0 : (1 - (t - 0.7) / 0.3);
    final paint = Paint();
    for (final p in pieces) {
      final x = o.dx + p.vx * secs * 0.6;
      final y = o.dy + p.vy * secs * 0.6 + 0.5 * 900 * secs * secs * 0.6; // 중력
      paint.color = p.color.withValues(alpha: fade.clamp(0, 1));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.spin * secs);
      if (p.round) {
        canvas.drawCircle(Offset.zero, p.size / 2, paint);
      } else {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.5), const Radius.circular(1.5)), paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
