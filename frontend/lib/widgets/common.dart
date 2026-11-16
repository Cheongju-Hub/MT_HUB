import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme.dart';
import 'package:flutter_svg/flutter_svg.dart';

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

/// 숫자만 받는 입력칸 — 웹 키보드는 문자도 받아 "1.5만"이 15원으로 읽히거나, 서버 Integer(약 21억)를 넘는
/// 자릿수가 그대로 가서 알 수 없는 오류가 났다. [maxDigits]로 자릿수를 막고, [grouping]이면 1,430,000처럼 콤마를 넣는다.
/// 읽을 때는 [digitsOf]로 콤마를 뺀다.
class NumberInputFormatter extends TextInputFormatter {
  final int maxDigits;
  final bool grouping;
  const NumberInputFormatter({required this.maxDigits, this.grouping = false});

  /// 원 단위 금액 (10억 미만)
  static const won = NumberInputFormatter(maxDigits: 9, grouping: true);
  /// 인원
  static const people = NumberInputFormatter(maxDigits: 4);

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    final end = newValue.selection.end.clamp(0, newValue.text.length);
    // 커서는 뒤에서 몇 번째 숫자였는지를 지킨다 (콤마가 늘거나 줄어도 입력 위치가 튀지 않게)
    var digitsAfter = newValue.text.substring(end).replaceAll(RegExp(r'[^0-9]'), '').length;
    // 콤마 하나만 지운 경우 — 콤마만 빠지고 숫자는 그대로라 다시 같은 글이 돼, 아무리 눌러도 안 지워졌다.
    // 백스페이스(커서가 한 칸 앞으로)면 콤마 앞 숫자, Delete 키(웹·노트북, 커서 그대로)면 콤마 뒤 숫자를 지운다.
    // 같은 숫자를 붙여넣기("1,000" 전체 선택 → "1000")처럼 콤마 하나만 지운 게 아니면 건드리지 않는다
    final old = oldValue.text;
    final oldEnd = oldValue.selection.end;
    final oneCommaRemoved = grouping && oldValue.selection.isCollapsed && newValue.text.length == old.length - 1 &&
        digits == old.replaceAll(RegExp(r'[^0-9]'), '');
    final before = newValue.text.substring(0, end).replaceAll(RegExp(r'[^0-9]'), '').length;
    if (oneCommaRemoved && end == oldEnd - 1 && oldEnd - 1 >= 0 && old[oldEnd - 1] == ',' && before > 0) {
      digits = digits.substring(0, before - 1) + digits.substring(before);
    } else if (oneCommaRemoved && end == oldEnd && oldEnd < old.length && old[oldEnd] == ',' && before < digits.length) {
      digits = digits.substring(0, before) + digits.substring(before + 1);
      digitsAfter--;
    }
    if (digits.length > maxDigits) return oldValue;
    // 앞자리 0 제거 (0012 → 12), 0 하나는 그대로
    final trimmed = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final text = grouping && trimmed.isNotEmpty ? formatWon(int.parse(trimmed)) : trimmed;
    var offset = text.length;
    for (var seen = 0; offset > 0 && seen < digitsAfter; offset--) {
      if (RegExp(r'[0-9]').hasMatch(text[offset - 1])) seen++;
    }
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: offset));
  }
}

/// 시트 안에서 보내는 중인 저장. 보내는 중에 시트가 아래로 끌려 닫혀도(PopScope는 끌기를 못 막는다) 연 쪽이
/// [PendingSave.result]로 끝까지 기다려 결과를 받는다 — 전에는 서버엔 저장됐는데 화면은 "안 보냄"으로 남았다
class PendingSave {
  Future<void>? future;

  /// 시트가 돌려준 값이 있으면 그것, 없으면(끌어서 닫힘) 보내던 저장이 성공했는지
  Future<bool> result(bool? popped) async {
    if (popped != null) return popped;
    final f = future;
    if (f == null) return false;
    try {
      await f;
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// 서버 결과를 기다리는 동안 화면을 막고 진행 표시를 띄운다. 확인 창을 닫은 뒤 수락·거절이 몇 초 걸리는 동안
/// 아무 표시가 없어 같은 버튼을 다시 누르거나 앱이 멈춘 줄 알았다
Future<T> runWithProgress<T>(BuildContext context, Future<T> Function() task, {String label = '처리하고 있어요'}) async {
  final nav = Navigator.of(context, rootNavigator: true);
  // 닫을 때는 이 진행 창만 — 기다리는 사이 알림 배너를 눌러 다른 화면이 위에 열리거나 세션 만료로 로그인 화면이 되면
  // pop()은 그 화면을 닫아 버리고 진행 창은 영영 남았다
  final route = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: Center(
        child: Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          child: Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
                const SizedBox(height: 12),
                Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark)),
              ]),
            ),
          ),
        ),
      ),
    ),
  );
  nav.push(route);
  try {
    return await task();
  } finally {
    if (route.isActive) nav.removeRoute(route);
  }
}

/// 찜을 서버에 저장하지 못했을 때 — 하트는 이미 되돌려졌고, 왜 안 됐는지만 알린다
void showWishFailed(BuildContext context) {
  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
    content: Text('찜을 저장하지 못했어요. 네트워크를 확인하고 다시 눌러 주세요'),
    behavior: SnackBarBehavior.floating,
    backgroundColor: AppColors.orange,
    duration: Duration(seconds: 2),
  ));
}

/// 입력칸 글에서 숫자만 읽는다 ("1,430,000" → 1430000). 숫자가 없으면 null
int? digitsOf(String text) => int.tryParse(text.replaceAll(RegExp(r'[^0-9]'), ''));

/// 사진 주소 → 이미지. Mock 모드의 사진은 data URI라 네트워크를 타지 않는다
ImageProvider appImageProvider(String url) => url.startsWith('data:')
    ? MemoryImage(UriData.parse(url).contentAsBytes())
    : url.startsWith('asset:')
        ? AssetImage(url.substring(6)) // Mock 데모 서비스 사진 (assets/demo_photos — 실서버 시드와 같은 사진)
        : NetworkImage(url);

/// 사진 한 장 — 불러오지 못해도 빈칸 대신 자리표시를 보여준다
class AppImage extends StatelessWidget {
  final String url;
  final BoxFit fit;
  const AppImage(this.url, {super.key, this.fit = BoxFit.cover});

  @override
  Widget build(BuildContext context) {
    // 올린 사진은 최대 1920px — 40~48px 썸네일에도 원본 크기로 풀어 사장님 서비스 화면(서비스 × 사진 10장)에서 메모리를 크게 썼다.
    // 그려지는 칸에 맞춰 줄여 푼다. cover는 사진의 짧은 변이 칸을 채워야 해서 긴 변을 칸의 큰 쪽 2배까지(가로세로 2:1 사진까지 선명)
    return LayoutBuilder(builder: (context, box) {
      final side = math.max(box.maxWidth, box.maxHeight);
      final target = side.isFinite && side > 0 ? (side * MediaQuery.devicePixelRatioOf(context) * 2).ceil() : null;
      return _image(target == null ? appImageProvider(url) : ResizeImage(appImageProvider(url), width: target, height: target, policy: ResizeImagePolicy.fit));
    });
  }

  Widget _image(ImageProvider provider) {
    return Image(
      image: provider,
      fit: fit,
      width: double.infinity,
      height: double.infinity,
      // 불러오는 동안에도 빈칸(투명)이 아니라 옅은 사진 칸 — 느린 망에서 사진 자리가 사라진 것처럼 보였다
      frameBuilder: (_, child, frame, sync) => sync || frame != null
          ? child
          : Container(color: AppColors.bg, alignment: Alignment.center, child: const Icon(Icons.image_outlined, size: 22, color: AppColors.border)),
      errorBuilder: (_, _, _) => Container(
        color: AppColors.bg,
        alignment: Alignment.center,
        child: const Icon(Icons.image_not_supported_outlined, size: 24, color: AppColors.light),
      ),
    );
  }
}

/// 단어 뒤에 맞는 목적격 조사를 붙인다 — 체크인 날짜를, 인원을
String withObjectParticle(String word) {
  if (word.isEmpty) return word;
  final code = word.codeUnitAt(word.length - 1);
  final hangul = code >= 0xAC00 && code <= 0xD7A3;
  return '$word${hangul && (code - 0xAC00) % 28 == 0 ? '를' : '을'}';
}

/// 탭 안에 하위 화면이 열려 있으면 뒤로가기를 먼저 처리한다. 처리했으면 true
abstract class TabBackHandler {
  bool handleTabBack();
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
          mainAxisSize: MainAxisSize.min, // 스크롤 목록 안에서도 쓴다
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

// ════════════════════════════════════════════════
// 소셜 로그인 원형 버튼 — 각 사 브랜드 가이드의 공식 심볼을 SVG로 그린다
//  · 카카오: #FEE500 배경 + 검정 말풍선 심볼
//  · 네이버: #03C75A 배경 + 흰색 N 심볼
//  · 구글  : 흰 배경 + 4색 G 로고
//  (이미지 파일이 없어도 깨지지 않도록 PNG 대신 벡터로 내장)
// ════════════════════════════════════════════════
enum SocialBrand { kakao, naver, google }

class _BrandSpec {
  final Color bg;
  final Color shadow;
  final String svg;
  final double logoScale; // 버튼 지름 대비 로고 크기
  final bool border;
  const _BrandSpec(this.bg, this.shadow, this.svg, this.logoScale, {this.border = false});
}

const _kakaoSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 18 18">
  <path fill="#000000" fill-opacity="0.9" d="M9 1.5C4.58 1.5 1 4.32 1 7.8c0 2.24 1.49 4.21 3.74 5.32-.16.6-.6 2.2-.69 2.54-.11.42.15.42.32.3.13-.09 2.1-1.43 2.95-2.01.55.08 1.11.12 1.68.12 4.42 0 8-2.82 8-6.3S13.42 1.5 9 1.5z"/>
</svg>''';

const _naverSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20">
  <path fill="#FFFFFF" d="M13.56 10.7 6.15 0H0v20h6.44V9.3L13.85 20H20V0h-6.44v10.7z"/>
</svg>''';

const _googleSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">
  <path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/>
  <path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/>
  <path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/>
  <path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/>
</svg>''';

const _brandSpecs = {
  SocialBrand.kakao: _BrandSpec(Color(0xFFFEE500), Color(0xFFFEE500), _kakaoSvg, 0.46),
  SocialBrand.naver: _BrandSpec(Color(0xFF03C75A), Color(0xFF03C75A), _naverSvg, 0.32),
  SocialBrand.google: _BrandSpec(Colors.white, Colors.black, _googleSvg, 0.40, border: true),
};

class SocialIconBtn extends StatefulWidget {
  final SocialBrand brand;
  final String label;
  final VoidCallback? onTap;
  final double size;
  const SocialIconBtn({super.key, required this.brand, required this.label, this.onTap, this.size = 64});

  @override
  State<SocialIconBtn> createState() => SocialIconBtnState();
}

class SocialIconBtnState extends State<SocialIconBtn> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final spec = _brandSpecs[widget.brand]!;
    final size = widget.size;
    final logo = size * spec.logoScale;

    return Semantics(
      button: true,
      label: '${widget.label} 로그인',
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap?.call();
        },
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
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: spec.bg,
                  shape: BoxShape.circle,
                  border: spec.border ? Border.all(color: AppColors.border, width: 1.5) : null,
                  boxShadow: [
                    BoxShadow(
                      color: spec.shadow.withAlpha(_pressed ? 20 : 38),
                      blurRadius: _pressed ? 4 : 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: SvgPicture.string(spec.svg, width: logo, height: logo),
              ),
            ),
            const SizedBox(height: 9),
            Text(widget.label,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.mid, letterSpacing: -0.2)),
          ],
        ),
      ),
    );
  }
}

/// 가로형 소셜 로그인 버튼 — 각 사 가이드 색 (카카오 #FEE500 / 네이버 #03C75A / 구글 흰 배경+테두리)
class SocialWideButton extends StatefulWidget {
  final SocialBrand brand;
  final String label;
  final VoidCallback? onTap;
  final double height;
  const SocialWideButton({super.key, required this.brand, required this.label, this.onTap, this.height = 54});

  @override
  State<SocialWideButton> createState() => _SocialWideButtonState();
}

class _SocialWideButtonState extends State<SocialWideButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final spec = _brandSpecs[widget.brand]!;
    final fg = switch (widget.brand) {
      SocialBrand.kakao => const Color(0xD9000000), // 카카오 가이드: 검정 85%
      SocialBrand.naver => Colors.white,
      SocialBrand.google => const Color(0xFF1F1F1F),
    };
    final logo = switch (widget.brand) {
      SocialBrand.kakao => 20.0,
      SocialBrand.naver => 14.0,
      SocialBrand.google => 18.0,
    };
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap?.call();
        },
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1,
          duration: const Duration(milliseconds: 100),
          child: Container(
            height: widget.height,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: spec.bg,
              borderRadius: BorderRadius.circular(14),
              border: spec.border ? Border.all(color: AppColors.border, width: 1.5) : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SvgPicture.string(spec.svg, width: logo, height: logo),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: fg)),
                ),
              ],
            ),
          ),
        ),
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

/// 위쪽 히어로(색 배경·사진) 아래로 내용이 스크롤되는 상세 화면용.
/// 히어로가 지나가면 상태 표시줄 뒤에 배경을 깔아, 시계·배터리 아이콘과 글자가 겹쳐 보이지 않게 한다.
/// 상태 표시줄 아이콘도 히어로 위에서는 흰색, 배경 위에서는 검은색으로 바꾼다.
/// [onBack]을 주면 배경과 함께 뒤로가기·[title]이 있는 작은 상단바도 나타난다 —
/// 뒤로가기 버튼이 히어로 안에 있어 스크롤하면 같이 사라졌다(제안 목록으로 바로 내려가는 요청 상세에서 특히).
class StatusBarScrim extends StatefulWidget {
  const StatusBarScrim({super.key, required this.child, this.showAfter = 160, this.color = AppColors.bg, this.title, this.onBack});

  final Widget child;
  /// 이만큼 스크롤하면 배경을 깐다 (히어로 높이 - 상태 표시줄 높이 쯤)
  final double showAfter;
  final Color color;
  final String? title;
  final VoidCallback? onBack;

  @override
  State<StatusBarScrim> createState() => _StatusBarScrimState();
}

class _StatusBarScrimState extends State<StatusBarScrim> {
  final _shown = ValueNotifier(false);

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final bar = widget.onBack != null;
    return Stack(
      children: [
        NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) {
            if (n.depth == 0 && n.metrics.axis == Axis.vertical) _shown.value = n.metrics.pixels > widget.showAfter;
            return false;
          },
          child: widget.child,
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: top + (bar ? 52 : 0),
          child: ValueListenableBuilder<bool>(
            valueListenable: _shown,
            builder: (context, shown, _) => IgnorePointer(
              ignoring: !shown || !bar,
              child: AnnotatedRegion<SystemUiOverlayStyle>(
                value: shown ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
                child: AnimatedOpacity(
                  opacity: shown ? 1 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: !bar
                      ? ColoredBox(color: widget.color)
                      : DecoratedBox(
                          decoration: BoxDecoration(color: widget.color, border: const Border(bottom: BorderSide(color: AppColors.border))),
                          child: Padding(
                            padding: EdgeInsets.only(top: top),
                            // 숨겨져 있을 때는 내용을 만들지 않는다 (같은 제목이 화면에 두 번 잡히지 않게)
                            child: !shown
                                ? const SizedBox.shrink()
                                : Row(
                                    children: [
                                      IconButton(
                                        tooltip: '뒤로',
                                        onPressed: widget.onBack,
                                        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: AppColors.dark),
                                      ),
                                      Expanded(
                                        child: Text(widget.title ?? '', maxLines: 1, overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.dark)),
                                      ),
                                      const SizedBox(width: 16),
                                    ],
                                  ),
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 화면이 처음 채워질 때 카드가 차례로 살짝 올라오며 나타난다 — 한꺼번에 툭 바뀌던 첫 화면에 생기를 준다.
/// [playUntil] 전에 처음 그려질 때만 움직이고, 그 뒤에(목록을 내렸다 올려 다시 그려질 때 등)는 그대로 보인다
class EntranceFade extends StatelessWidget {
  final Widget child;
  final int order; // 0, 1, 2… 순서대로 70ms씩 늦게
  final DateTime? playUntil;
  const EntranceFade({super.key, required this.child, this.order = 0, this.playUntil});

  @override
  Widget build(BuildContext context) {
    final until = playUntil;
    if (until == null || DateTime.now().isAfter(until) || (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) return child;
    final delay = order * 70;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + delay),
      curve: Interval(delay / (420 + delay), 1, curve: Curves.easeOutCubic),
      builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 18), child: c)),
      child: child,
    );
  }
}
