import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../core/korean_text.dart';
import '../models/reverse_data.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../services/app_mode.dart';
import '../services/demo_catalog.dart';
import '../widgets/auth_kit.dart';
import '../widgets/common.dart';
import 'main_navigation.dart';
import 'signup_screen.dart';

// ════════════════════════════════════════════════
// 로그인 — 소셜 우선 (대학생 대부분 카카오) / 이메일은 아래에서 올라오는 시트
//  위: 카피 + "제안 도착" 알림 카드와 카테고리 스티커
//  아래: 카카오 · 네이버 · 구글 → 이메일 로그인 · 회원가입
// ════════════════════════════════════════════════
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with TickerProviderStateMixin {
  static const _demoEmail = 'demo@spacehub.local';
  static const _demoPassword = 'hubdemo1234';

  // 발표·전시용 빌드(config/exhibition.json, DEMO_ACCOUNTS=true)만 — 시연 계정을 눌러서 바로 들어간다.
  // 서버는 같은 이메일로 5번 틀리면 정상 비밀번호도 10분 잠근다(I-14). 전시장에서 관람객이 비밀번호를 잘못 치면
  // 시연 계정이 잠기므로, 타이핑 없이 들어가고 한 계정이 잠기면 같은 역할의 다른 계정으로 바로 바꾼다
  static const _demoAccountsEnabled = bool.fromEnvironment('DEMO_ACCOUNTS');
  static const _seedPassword = String.fromEnvironment('DEMO_PASSWORD', defaultValue: 'spacehub2026');

  bool _busy = false;
  late final _float = AnimationController(vsync: this, duration: const Duration(milliseconds: 4000))..repeat();
  late final _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();

  @override
  void dispose() {
    _float.dispose();
    _enter.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.dark,
      duration: const Duration(seconds: 2),
    ));
  }

  /// 로그인 성공 후 — ApiService가 UserSession에 이름/이메일/JWT를 세팅해 둔 상태
  Future<void> _enterApp() async {
    final navigator = Navigator.of(context);
    await UserSession.instance.persist(); // 이름, 이메일, 액세스/리프레시 토큰을 저장해 새로고침해도 로그인 유지
    navigator.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const MainNavigationScreen()), (_) => false);
  }

  Future<void> _social(String provider) async {
    if (_busy) return;
    setState(() => _busy = true);
    bool ok;
    try {
      ok = await ApiService.socialLogin(provider);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(ApiService.errorMessage(e, fallback: '로그인에 실패했어요'));
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) await _enterApp(); // false = 사용자가 팝업을 닫음 → 조용히 무시
  }

  /// Mock 전용 — 데모 계정으로 바로 입장
  Future<void> _demo() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await ApiService.login(_demoEmail, _demoPassword);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      await clearHostMode(); // 다음 관람객이 앞 사람이 바꿔 둔 사장님 모드로 들어오지 않게
      await _enterApp();
    } else {
      _toast('데모 로그인에 실패했어요');
    }
  }

  Future<void> _openDemoAccounts() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _DemoAccountSheet(password: _seedPassword),
    );
    if (!mounted) return;
    if (ok == true) await _enterApp();
  }

  Future<void> _openEmailLogin() async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _EmailLoginSheet(demoEmail: _demoEmail, demoPassword: _demoPassword),
    );
    if (!mounted) return;
    if (result == 'ok') await _enterApp();
    if (result == 'signup') _openSignUp();
  }

  void _openSignUp() => Navigator.of(context).push(SlideRoute(page: const SignUpScreen()));

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false, // ✅ 로그인 화면에서 뒤로가기로 앱 이상 동작 방지
      child: Scaffold(
        backgroundColor: AppColors.surface,
        bottomNavigationBar: ApiService.isMissingServerUrl
            ? Container(
                color: AppColors.orange,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                child: const SafeArea(
                  top: false,
                  child: Text(
                    '서버 주소 없이 빌드된 앱이에요. config/prod.json으로 다시 빌드해주세요.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
              )
            : null,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: LayoutBuilder(
                builder: (_, c) => SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
                  // 서버 주소 없이 빌드된 앱이면 첫 화면에서 바로 알린다 (전시용 빌드 실수 방지)
                  // 화면이 크면 세 덩어리를 위·가운데·아래로 벌리고, 작으면 그대로 스크롤
                  // (IntrinsicHeight는 형광펜 WidgetSpan과 함께 쓸 수 없어서 minHeight + spaceBetween 사용)
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: math.max(0, c.maxHeight - 32)),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildTopBar(),
                            const SizedBox(height: 28),
                            _fadeUp(0.0, _buildCopy()),
                          ],
                        ),
                        // 작은 폰(높이 700 미만)에서는 장식 그림을 빼서 로그인 버튼이 첫 화면에 다 보이게
                        if (c.maxHeight >= 700)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: _fadeUp(0.15, _StickerStage(float: _float)),
                          )
                        else
                          const SizedBox(height: 24),
                        _fadeUp(0.3, _buildActions()),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 순서대로 아래에서 살짝 떠오르며 나타나기
  Widget _fadeUp(double delay, Widget child) {
    final curve = CurvedAnimation(parent: _enter, curve: Interval(delay, math.min(1, delay + 0.7), curve: Curves.easeOutCubic));
    return AnimatedBuilder(
      animation: curve,
      builder: (_, c) => Opacity(
        opacity: curve.value,
        child: Transform.translate(offset: Offset(0, (1 - curve.value) * 18), child: c),
      ),
      child: child,
    );
  }

  Widget _buildTopBar() {
    return Row(
      children: [
        // 아주 큰 글씨에서 "데모로 둘러보기"와 겹쳐 넘치지 않게 로고가 줄어든다
        const Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text.rich(
          TextSpan(
            text: 'SPACE',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.primary, letterSpacing: -0.3),
            children: [TextSpan(text: ' HUB', style: TextStyle(color: AppColors.dark))],
          ),
        ))),
        const Spacer(),
        if (_demoAccountsEnabled && !ApiService.isMockMode)
          GestureDetector(
            onTap: _busy ? null : _openDemoAccounts,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(color: AppColors.yellowBg, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.yellow)),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.co_present_rounded, size: 14, color: Color(0xFF9A6B00)),
                  SizedBox(width: 5),
                  Text('시연 계정', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF7A5400))),
                ],
              ),
            ),
          ),
        if (ApiService.isMockMode)
          GestureDetector(
            onTap: _demo,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(color: AppColors.yellowBg, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.yellow)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _busy
                      ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.8, color: Color(0xFF9A6B00)))
                      : const Icon(Icons.science_rounded, size: 14, color: Color(0xFF9A6B00)), // 이모지 글꼴 없는 웹에서도 보이게
                  const SizedBox(width: 5),
                  const Text('데모로 둘러보기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF7A5400))),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCopy() {
    const headline = TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: AppColors.dark, height: 1.28, letterSpacing: -1.3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            style: headline,
            children: [
              TextSpan(text: '단체 모임 준비,\n이제 '),
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: MarkerText('받아만', style: headline),
              ),
              TextSpan(text: keepWords(' 보세요')),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text('원하는 조건만 올리면\n사장님들이 먼저 가격을 보내드려요.',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w400, color: AppColors.mid, height: 1.55)),
      ],
    );
  }

  // 소셜 로그인은 웹 팝업으로만 된다(앱은 서버 변경 필요, qa_backlog Q31). 안 되는 곳에서는 이메일을 주 버튼으로
  bool get _socialAvailable => kIsWeb && !ApiService.isMockMode;

  Widget _buildHint() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: AppColors.dark, borderRadius: BorderRadius.circular(20)),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bolt_rounded, size: 14, color: Color(0xFFFFD84D)), // 이모지 글꼴이 없는 웹에서도 보이게 아이콘으로
              SizedBox(width: 2),
              Text('3초면 시작해요', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
            ],
          ),
        ),
        CustomPaint(size: const Size(12, 6), painter: _TrianglePainter(AppColors.dark)),
        const SizedBox(height: 6),
      ],
    );
  }

  Widget _buildActions() {
    if (!_socialAvailable) {
      return Column(
        children: [
          _buildHint(),
          AuthButton(label: '이메일로 가입하고 시작하기', onTap: _busy ? null : _openSignUp),
          const SizedBox(height: 10),
          // 아주 큰 글씨에서 한 줄에 안 들어가면 "이메일로 로그인"이 다음 줄로
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('이미 계정이 있나요?', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.mid)),
              TextButton(
                onPressed: _busy ? null : _openEmailLogin,
                child: const Text('이메일로 로그인', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.primary)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(keepWords('시작하면 서비스 이용약관과 개인정보 처리방침에 동의하게 돼요'),
              textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400, color: AppColors.light)),
        ],
      );
    }
    return Column(
      children: [
        _buildHint(),
        SocialWideButton(brand: SocialBrand.kakao, label: '카카오로 시작하기', onTap: _busy ? null : () => _social('kakao')),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: SocialWideButton(brand: SocialBrand.naver, label: '네이버', height: 52, onTap: _busy ? null : () => _social('naver'))),
            const SizedBox(width: 10),
            Expanded(child: SocialWideButton(brand: SocialBrand.google, label: 'Google', height: 52, onTap: _busy ? null : () => _social('google'))),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton(
              onPressed: _busy ? null : _openEmailLogin,
              child: const Text('이메일로 로그인', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark)),
            ),
            Container(width: 1, height: 12, color: AppColors.border),
            TextButton(
              onPressed: _busy ? null : _openSignUp,
              child: const Text('이메일로 가입', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.primary)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(keepWords('시작하면 서비스 이용약관과 개인정보 처리방침에 동의하게 돼요'),
            textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400, color: AppColors.light)),
      ],
    );
  }
}

class _TrianglePainter extends CustomPainter {
  final Color color;
  const _TrianglePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _TrianglePainter old) => old.color != color;
}

// ════════════════════════════════════════════════
// 스티커 무대 — "제안 도착" 알림 카드 + 둥둥 떠다니는 카테고리 스티커
// ════════════════════════════════════════════════
class _StickerStage extends StatelessWidget {
  final Animation<double> float;
  const _StickerStage({required this.float});

  // (정렬 위치, 기울기, 위상, 이모지, 이름, 글자색, 배경색)
  // ※ 로그인 화면이 IntrinsicHeight 안에 있어서 LayoutBuilder 대신 Align으로 배치한다
  static const _stickers = [
    (Alignment(-1.0, -0.96), -0.12, 0.0, '🏡', '펜션', Color(0xFF0E8F63), Color(0xFFE3F8F0)),
    (Alignment(1.0, -1.0), 0.10, 1.2, '🚌', '전세버스', Color(0xFF1F63D6), Color(0xFFE8F1FF)),
    (Alignment(1.0, 0.96), -0.08, 2.4, '🎉', '파티룸', Color(0xFFD23C77), Color(0xFFFFE8F0)),
    (Alignment(-1.0, 1.0), 0.09, 3.6, '🍽️', '식당', Color(0xFFE0632A), Color(0xFFFFEEE3)),
    (Alignment(0.05, 1.08), -0.04, 4.8, '🧩', '워크숍', Color(0xFF6A4BE0), Color(0xFFEEE9FF)),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 236,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: float,
        builder: (_, _) {
          final t = float.value * 2 * math.pi;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              // 은은한 배경 원
              Center(
                child: Container(
                  width: 240,
                  height: 236,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(colors: [AppColors.primary3, Color(0x00E9EDFF)]),
                  ),
                ),
              ),
              for (final s in _stickers)
                Align(
                  alignment: s.$1,
                  child: Transform.translate(
                    offset: Offset(0, math.sin(t + s.$3) * 5),
                    child: Transform.rotate(angle: s.$2, child: _Sticker(label: s.$5, fg: s.$6, bg: s.$7)),
                  ),
                ),
              Center(
                child: Transform.translate(
                  offset: Offset(0, math.sin(t + 0.8) * 3),
                  child: Transform.rotate(angle: -0.03, child: const _OfferCard()),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Sticker extends StatelessWidget {
  final String label;
  final Color fg;
  final Color bg;
  const _Sticker({required this.label, required this.fg, required this.bg});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: [BoxShadow(color: fg.withAlpha(40), blurRadius: 12, offset: const Offset(0, 5))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(catMeta(label).icon, size: 16, color: fg), // 이모지 대신 아이콘 — 웹에서 이모지 글꼴 없이도 보이게
        const SizedBox(width: 5),
        Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: fg)),
      ]),
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard();

  @override
  Widget build(BuildContext context) {
    // 로그인 화면 장식용 미리보기 카드 — 그림처럼 고정 크기로 둔다
    return MediaQuery.withClampedTextScaling(maxScaleFactor: 1.0, child: Container(
      width: 252,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [BoxShadow(color: AppColors.dark.withAlpha(24), blurRadius: 30, offset: const Offset(0, 14))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(7)),
                child: const Icon(Icons.notifications_rounded, size: 14, color: Colors.white),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('새 제안 3개 도착', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: AppColors.dark)),
              ),
              const Text('방금', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.light)),
            ],
          ),
          const SizedBox(height: 12),
          const Text('대청호 단체펜션 · 1박 30명', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.mid)),
          const SizedBox(height: 3),
          Row(
            children: [
              const Text('₩960,000', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: AppColors.green3, borderRadius: BorderRadius.circular(8)),
                child: const Text('예산보다 20%↓', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: AppColors.successGreen)),
              ),
            ],
          ),
        ],
      ),
    ));
  }
}

// ════════════════════════════════════════════════
// 이메일 로그인 시트 — 로그인 / 비밀번호 재설정을 한 시트에서 전환
//  결과: 'ok' = 로그인 성공, 'signup' = 회원가입으로 이동
// ════════════════════════════════════════════════
class _EmailLoginSheet extends StatefulWidget {
  final String demoEmail;
  final String demoPassword;
  const _EmailLoginSheet({required this.demoEmail, required this.demoPassword});

  @override
  State<_EmailLoginSheet> createState() => _EmailLoginSheetState();
}


class _EmailLoginSheetState extends State<_EmailLoginSheet> {
  static final _emailRegex = RegExp(r'^[\w-.]+@([\w-]+\.)+[\w-]{2,}$');

  final _emailCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  final _pwFocus = FocusNode();
  bool _pwVisible = false;
  bool _loading = false;
  String? _error;
  String? _emailError; // 이메일 형식 오류는 이메일 칸 아래에 (전에는 비밀번호 칸이 빨개져 무엇을 고칠지 헷갈렸다)

  @override
  void dispose() {
    _emailCtrl.dispose();
    _pwCtrl.dispose();
    _pwFocus.dispose();
    super.dispose();
  }

  bool get _emailValid => _emailRegex.hasMatch(_emailCtrl.text.trim());

  Future<void> _login() async {
    if (_loading) return;
    if (!_emailValid) {
      setState(() => _emailError = '이메일 형식을 확인해주세요');
      return;
    }
    if (_pwCtrl.text.isEmpty) {
      setState(() => _error = '비밀번호를 입력해주세요');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final ok = await ApiService.login(_emailCtrl.text.trim(), _pwCtrl.text);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop('ok');
    } else {
      setState(() {
        _loading = false;
        // 서버가 준 이유(잘못된 정보, 시도가 너무 많아 잠시 잠김 등)를 그대로 보여준다
        final reason = ApiService.lastAuthError;
        // 5번 틀리면 서버가 10분 잠근다(I-14) — "잠시 후"만으로는 언제 다시 되는지 몰라 계속 눌러 보게 된다
        _error = reason == null ? '이메일 또는 비밀번호가 올바르지 않아요' : reason.contains('로그인 시도가 너무 많') ? '여러 번 틀려서 이 계정이 잠깐 잠겼어요. 10분 뒤에 다시 로그인해 주세요' : reason;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        // 이메일 칸이 바로 포커스돼 키보드가 늘 올라온다. 작은 폰·큰 글씨에서는 시트가 키보드 위 남은 자리보다 커서 157px 넘쳤다 —
        // 입력칸은 스크롤, 로그인 버튼·가입 안내는 늘 아래에 보이게. 키보드가 있으면 아래 여백도 줄인다
        padding: EdgeInsets.fromLTRB(24, 12, 24, MediaQuery.of(context).viewInsets.bottom > 0 ? 8 : 28),
        child: SafeArea(
          top: false,
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 22),
                Flexible(child: SingleChildScrollView(child: _buildLogin())),
                const SizedBox(height: 4),
                AuthButton(
                  label: '로그인',
                  loading: _loading,
                  onTap: _emailCtrl.text.isNotEmpty && _pwCtrl.text.isNotEmpty ? _login : null,
                ),
                const SizedBox(height: 10),
                Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop('signup'),
                    child: const Text.rich(
                      TextSpan(
                        text: '아직 계정이 없나요?  ',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.mid),
                        children: [TextSpan(text: '회원가입', style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.primary))],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _title(String title, String sub) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.6)),
          const SizedBox(height: 4),
          Text(sub, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: AppColors.mid)),
          const SizedBox(height: 20),
        ],
      );

  Widget _buildLogin() {
    return Column(
      key: const ValueKey('login'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('이메일로 로그인', '가입할 때 쓴 이메일과 비밀번호를 입력해주세요'),
        AuthField(
          controller: _emailCtrl,
          hint: '이메일',
          icon: Icons.mail_outline_rounded,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {
            _error = null;
            _emailError = null;
          }),
          status: _emailError != null ? FieldStatus.error : FieldStatus.idle,
          helper: _emailError,
          onSubmitted: (_) => _pwFocus.requestFocus(),
        ),
        const SizedBox(height: 10),
        AuthField(
          controller: _pwCtrl,
          focusNode: _pwFocus,
          hint: '비밀번호',
          icon: Icons.lock_outline_rounded,
          obscure: !_pwVisible,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _login(),
          status: _error != null ? FieldStatus.error : FieldStatus.idle,
          helper: _error,
          suffix: IconButton(
  tooltip: '비밀번호 표시',
            splashRadius: 18,
            onPressed: () => setState(() => _pwVisible = !_pwVisible),
            icon: Icon(_pwVisible ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20, color: AppColors.light),
          ),
        ),
        Row(
          children: [
            if (ApiService.isMockMode)
              TextButton(
                onPressed: () => setState(() {
                  _emailCtrl.text = widget.demoEmail;
                  _pwCtrl.text = widget.demoPassword;
                  _error = null;
                  _emailError = null;
                }),
                child: const Text('🧪 데모 계정 채우기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF9A6B00))),
              ),
          ],
        ),
      ],
    );
  }

}

// ════════════════════════════════════════════════
// 시연 계정 시트 (DEMO_ACCOUNTS 빌드만) — 누르면 시드 비밀번호로 바로 로그인
//  계정은 시드 스크립트(test/tools/seed_demo_data_test.dart)와 같은 규칙: 요청 작성 순서 = demo-guest-N,
//  서비스에 처음 나온 사장님 순서 = demo-host-N. 잠긴 계정은 표시만 하고 다른 계정을 고르게 둔다
// ════════════════════════════════════════════════
class _DemoAccount {
  final String role;
  final String name;
  final String email;
  final String note;
  const _DemoAccount(this.role, this.name, this.email, this.note);
}

class _DemoAccountSheet extends StatefulWidget {
  final String password;
  const _DemoAccountSheet({required this.password});

  @override
  State<_DemoAccountSheet> createState() => _DemoAccountSheetState();
}

class _DemoAccountSheetState extends State<_DemoAccountSheet> {
  String? _loadingEmail;
  final _failed = <String, String>{}; // 이메일 → 실패 이유 (잠김 / 기타)

  static List<_DemoAccount> get _accounts {
    final hosts = <String>[];
    for (final s in demoServices) {
      if (!hosts.contains(s.host)) hosts.add(s.host);
    }
    String guest(int n) => demoRequests.length >= n ? demoRequests[n - 1].author : '손님 $n';
    String host(int n) => hosts.length >= n ? hosts[n - 1] : '사장님 $n';
    return [
      _DemoAccount('손님', guest(1), 'demo-guest-1@spacehub.test', '대표 · 제안 2개 받은 요청'),
      _DemoAccount('손님', guest(2), 'demo-guest-2@spacehub.test', '예비'),
      _DemoAccount('사장님', host(2), 'demo-host-2@spacehub.test', '대표 · 견적 보낼 사장님'),
      _DemoAccount('사장님', host(1), 'demo-host-1@spacehub.test', '예비 · 이미 견적 보냄'),
      _DemoAccount('사장님', host(3), 'demo-host-3@spacehub.test', '예비 · 이미 견적 보냄'),
    ];
  }

  Future<void> _login(_DemoAccount a) async {
    if (_loadingEmail != null) return;
    setState(() => _loadingEmail = a.email);
    final ok = await ApiService.login(a.email, widget.password);
    if (!mounted) return;
    if (ok) {
      // 전시에선 관람객 모두가 같은 시연 계정을 쓴다 — 앞 관람객이 바꿔 둔 모드가 남지 않게, 누른 역할대로 연다
      await setHostMode(a.role == '사장님');
      if (!mounted) return;
      Navigator.of(context).pop(true);
      return;
    }
    final reason = ApiService.lastAuthError ?? '';
    setState(() {
      _loadingEmail = null;
      _failed[a.email] = reason.contains('너무 많') ? '잠깐 잠겼어요(최대 10분) · 다른 계정을 눌러 주세요' : (reason.isEmpty ? '로그인하지 못했어요' : reason);
    });
  }

  @override
  Widget build(BuildContext context) {
    final accounts = _accounts;
    return Container(
      decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 16),
              const Text('시연 계정으로 들어가기', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: AppColors.dark)),
              const SizedBox(height: 4),
              Text(keepWords('비밀번호 없이 눌러서 들어가요. 한 계정이 잠기면 같은 역할의 예비 계정을 눌러 주세요'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.mid)),
              const SizedBox(height: 14),
              for (final a in accounts) ...[
                _tile(a),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(_DemoAccount a) {
    final loading = _loadingEmail == a.email;
    final fail = _failed[a.email];
    final isHost = a.role == '사장님';
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _loadingEmail != null ? null : () => _login(a),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: fail != null ? AppColors.orange : AppColors.border)),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: isHost ? AppColors.yellowBg : AppColors.green3, borderRadius: BorderRadius.circular(8)),
                child: Text(a.role, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: isHost ? const Color(0xFF7A5400) : AppColors.successGreen)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.dark)),
                    const SizedBox(height: 2),
                    Text(fail ?? a.note, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fail != null ? AppColors.orange : AppColors.light)),
                  ],
                ),
              ),
              loading
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.chevron_right_rounded, color: AppColors.light),
            ],
          ),
        ),
      ),
    );
  }
}
