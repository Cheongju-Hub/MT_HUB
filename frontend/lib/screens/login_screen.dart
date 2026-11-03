import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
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
      _toast('로그인에 실패했어요: $e');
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
      await _enterApp();
    } else {
      _toast('데모 로그인에 실패했어요');
    }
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
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: LayoutBuilder(
                builder: (_, c) => SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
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
        const Text.rich(
          TextSpan(
            text: 'SPACE',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.primary, letterSpacing: -0.3),
            children: [TextSpan(text: ' HUB', style: TextStyle(color: AppColors.dark))],
          ),
        ),
        const Spacer(),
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
                      : const Text('🧪', style: TextStyle(fontSize: 12)),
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
        const Text.rich(
          TextSpan(
            style: headline,
            children: [
              TextSpan(text: '단체 모임 준비,\n이제 '),
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: MarkerText('받아만', style: headline),
              ),
              TextSpan(text: ' 보세요'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text('원하는 조건만 올리면\n사장님들이 먼저 가격을 보내드려요.',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w400, color: AppColors.mid, height: 1.55)),
      ],
    );
  }

  Widget _buildActions() {
    return Column(
      children: [
        // 말풍선 힌트
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: AppColors.dark, borderRadius: BorderRadius.circular(20)),
          child: const Text('⚡ 3초면 시작해요', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
        ),
        CustomPaint(size: const Size(12, 6), painter: _TrianglePainter(AppColors.dark)),
        const SizedBox(height: 6),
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
        const Text('시작하면 서비스 이용약관과 개인정보 처리방침에 동의하게 돼요',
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
                    child: Transform.rotate(angle: s.$2, child: _Sticker(emoji: s.$4, label: s.$5, fg: s.$6, bg: s.$7)),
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
  final String emoji;
  final String label;
  final Color fg;
  final Color bg;
  const _Sticker({required this.emoji, required this.label, required this.fg, required this.bg});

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
      child: Text('$emoji $label', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: fg)),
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
          const Text('가평 숲속 독채 · 1박 40명', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.mid)),
          const SizedBox(height: 3),
          Row(
            children: [
              const Text('₩1,200,000', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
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

enum _SheetMode { login, reset, resetSent }

class _EmailLoginSheetState extends State<_EmailLoginSheet> {
  static final _emailRegex = RegExp(r'^[\w-.]+@([\w-]+\.)+[\w-]{2,}$');

  final _emailCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  final _pwFocus = FocusNode();
  _SheetMode _mode = _SheetMode.login;
  bool _pwVisible = false;
  bool _loading = false;
  String? _error;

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
      setState(() => _error = '이메일 형식을 확인해주세요');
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
        _error = ApiService.lastAuthError ?? '이메일 또는 비밀번호가 올바르지 않아요';
      });
    }
  }

  Future<void> _sendReset() async {
    if (!_emailValid) {
      setState(() => _error = '이메일 형식을 확인해주세요');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    // 🔄 비밀번호 재설정 API가 생기면 여기서 호출 (예: POST /users/password-reset)
    await Future.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    setState(() {
      _loading = false;
      _mode = _SheetMode.resetSent;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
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
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: switch (_mode) {
                    _SheetMode.login => _buildLogin(),
                    _SheetMode.reset => _buildReset(),
                    _SheetMode.resetSent => _buildResetSent(),
                  },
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
          onChanged: (_) => setState(() => _error = null),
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
                }),
                child: const Text('🧪 데모 계정 채우기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF9A6B00))),
              ),
            const Spacer(),
            TextButton(
              onPressed: () => setState(() {
                _mode = _SheetMode.reset;
                _error = null;
              }),
              child: const Text('비밀번호를 잊었어요', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
            ),
          ],
        ),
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
    );
  }

  Widget _buildReset() {
    return Column(
      key: const ValueKey('reset'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('비밀번호 재설정', '가입한 이메일로 재설정 링크를 보내드려요'),
        AuthField(
          controller: _emailCtrl,
          hint: '이메일',
          icon: Icons.mail_outline_rounded,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.send,
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _sendReset(),
          status: _error != null ? FieldStatus.error : (_emailValid ? FieldStatus.ok : FieldStatus.idle),
          helper: _error,
        ),
        const SizedBox(height: 16),
        AuthButton(label: '재설정 링크 보내기', loading: _loading, onTap: _emailCtrl.text.isNotEmpty ? _sendReset : null),
        Center(
          child: TextButton(
            onPressed: () => setState(() => _mode = _SheetMode.login),
            child: const Text('로그인으로 돌아가기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.mid)),
          ),
        ),
      ],
    );
  }

  Widget _buildResetSent() {
    return Column(
      key: const ValueKey('sent'),
      children: [
        const SizedBox(height: 8),
        Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(color: AppColors.primary3, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: const Text('📮', style: TextStyle(fontSize: 30)),
        ),
        const SizedBox(height: 16),
        const Text('메일을 보냈어요', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.dark)),
        const SizedBox(height: 6),
        Text('${_emailCtrl.text.trim()}\n메일함에서 링크를 눌러 새 비밀번호를 만들어주세요',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: AppColors.mid, height: 1.5)),
        const SizedBox(height: 22),
        AuthButton(label: '로그인으로 돌아가기', onTap: () => setState(() => _mode = _SheetMode.login)),
      ],
    );
  }
}
