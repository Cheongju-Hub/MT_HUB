import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../core/korean_text.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../widgets/auth_kit.dart';
import 'main_navigation.dart';

// ════════════════════════════════════════════════
// 회원가입 — 한 화면에 질문 하나 (이름 → 이메일 → 비밀번호 → 약관) → 환영
// ════════════════════════════════════════════════
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});
  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  static final _emailRegex = RegExp(r'^[\w-.]+@([\w-]+\.)+[\w-]{2,}$');
  static const _steps = 4;
  static const _terms = [
    ('service', true, '서비스 이용약관', 'SPACE HUB는 이용자의 조건을 사업자에게 전달하고 제안을 중개하는 서비스예요. 취소·환불은 이용일까지 남은 날에 따른 공통 규정을 따라요(마이 > 서비스 이용약관).'),
    ('privacy', true, '개인정보 수집·이용', '회원 식별, 요청과 제안 중개, 예약·결제 처리, 알림 발송을 위해 이름·이메일·예약 정보를 수집해요. 탈퇴하면 법령에 따른 보관 기간 이후 지워요.'),
    ('marketing', false, '혜택·이벤트 알림 받기', '시즌 할인, 새 사장님 입점, 이벤트 소식을 알림으로 보내드려요. 언제든 마이 > 알림 설정에서 끌 수 있어요.'),
  ];

  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  final _pwConfirmCtrl = TextEditingController();
  final _pwConfirmFocus = FocusNode();
  // 단계마다 입력칸에 바로 커서를 둔다 — autofocus만으로는 화면 전환 중이라 포커스가 안 잡혀,
  // 키보드가 닫힌 채로 매 단계 입력칸을 다시 눌러야 했다 (11/8 에뮬레이터)
  final _nameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _pwFocus = FocusNode();

  int _step = 0;
  bool _forward = true; // 화면 전환 방향
  bool _pwVisible = false;
  bool _tried = false; // "다음"을 눌러본 뒤에만 오류를 보여준다
  bool _loading = false;
  bool _done = false;
  String? _emailError;
  final _agreed = <String, bool>{for (final t in _terms) t.$1: false};

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _pwCtrl.dispose();
    _pwConfirmCtrl.dispose();
    _pwConfirmFocus.dispose();
    _nameFocus.dispose();
    _emailFocus.dispose();
    _pwFocus.dispose();
    super.dispose();
  }

  String get _name => _nameCtrl.text.trim();
  bool get _nameOk => _name.isNotEmpty;
  bool get _emailOk => _emailRegex.hasMatch(_emailCtrl.text.trim());
  bool get _pwLenOk => _pwCtrl.text.length >= 8;
  bool get _pwLetter => RegExp(r'[A-Za-z]').hasMatch(_pwCtrl.text);
  bool get _pwDigit => RegExp(r'\d').hasMatch(_pwCtrl.text);
  bool get _pwMatch => _pwConfirmCtrl.text.isNotEmpty && _pwCtrl.text == _pwConfirmCtrl.text;
  bool get _requiredAgreed => _terms.where((t) => t.$2).every((t) => _agreed[t.$1]!);
  bool get _allAgreed => _agreed.values.every((v) => v);

  bool get _stepValid => switch (_step) {
        0 => _nameOk,
        1 => _emailOk,
        2 => _pwLenOk && _pwMatch,
        _ => _requiredAgreed,
      };

  void _go(int step) {
    FocusScope.of(context).unfocus();
    setState(() {
      _forward = step > _step;
      _step = step;
      _tried = false;
    });
    final target = switch (step) { 0 => _nameFocus, 1 => _emailFocus, 2 => _pwFocus, _ => null };
    if (target != null) {
      // 전환 애니메이션이 새 입력칸을 붙인 뒤에 포커스
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) target.requestFocus();
      });
    }
  }

  void _next() {
    if (!_stepValid) {
      setState(() => _tried = true);
      return;
    }
    if (_step < _steps - 1) {
      _go(_step + 1);
    } else {
      _signUp();
    }
  }

  void _back() {
    if (_step == 0) {
      Navigator.of(context).pop();
    } else {
      _go(_step - 1);
    }
  }

  Future<void> _signUp() async {
    if (_loading) return;
    setState(() => _loading = true);
    final ok = await ApiService.signUp(_name, _emailCtrl.text.trim(), _pwCtrl.text);
    if (!mounted) return;
    if (!ok) {
      // 실패 이유별로 다음 할 일을 — 전에는 오프라인·서버 오류·가입 뒤 자동 로그인 실패까지 모두 "이미 가입된 이메일인지 확인"이었다
      final why = ApiService.lastAuthError;
      setState(() => _loading = false);
      if (why == ApiService.signUpDoneLoginFailed) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(why!), behavior: SnackBarBehavior.floating));
        Navigator.of(context).pop(); // 로그인 화면으로
        return;
      }
      if (why == null || why.contains('이메일')) {
        setState(() => _emailError = why == null ? '가입하지 못했어요. 이미 가입된 이메일인지 확인해주세요' : '$why 다른 이메일로 가입하거나 로그인해주세요');
        _go(1);
        return;
      }
      // 서버가 이름·비밀번호 규칙으로 거절했으면 다시 눌러도 같은 오류 — "다시 시도" 대신 그 칸으로 돌려보낸다
      final fieldStep = why.contains('비밀번호') ? 2 : why.contains('이름') ? 0 : null;
      if (fieldStep != null) _go(fieldStep);
      // 네트워크·서버 문제면 입력은 그대로 두고 다시 누르면 된다
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(why),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        action: fieldStep != null ? null : SnackBarAction(label: '다시 시도', textColor: Colors.white, onPressed: _signUp),
      ));
      return;
    }
    // ✅ ApiService.signUp이 가입 후 자동 로그인까지 처리해 UserSession에 JWT를 세팅함
    await UserSession.instance.persist();
    // 가입 때 고른 혜택·이벤트 알림 동의를 알림 설정의 마케팅 알림에 반영한다 (전에는 저장되지 않았다)
    final prefs = await ApiService.loadNotiPrefs();
    await ApiService.saveNotiPrefs({...prefs, 'marketing': _agreed['marketing'] ?? false});
    if (!mounted) return;
    setState(() {
      _loading = false;
      _done = true;
    });
  }

  void _start() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 0 && !_done,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_done) _back();
      },
      child: Scaffold(
        backgroundColor: AppColors.surface,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: _done ? _WelcomeView(name: _name, onStart: _start) : _buildSteps(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSteps() {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      excludeFromSemantics: true, // 키보드 닫기용 — 화면 읽기에서 이름 없는 큰 버튼으로 잡히지 않게
      behavior: HitTestBehavior.translucent,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 24, 0),
            child: Row(
              children: [
                AuthBackButton(onTap: _back),
                const SizedBox(width: 14),
                Expanded(child: _Progress(step: _step, total: _steps)),
                const SizedBox(width: 12),
                Text('${_step + 1}/$_steps', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.light)),
              ],
            ),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, anim) {
                final incoming = child.key == ValueKey(_step);
                final dx = (incoming == _forward) ? 0.12 : -0.12;
                return FadeTransition(
                  opacity: anim,
                  child: SlideTransition(position: Tween(begin: Offset(dx, 0), end: Offset.zero).animate(anim), child: child),
                );
              },
              child: SingleChildScrollView(
                key: ValueKey(_step),
                padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                child: switch (_step) {
                  0 => _buildName(),
                  1 => _buildEmail(),
                  2 => _buildPassword(),
                  _ => _buildTerms(),
                },
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
            child: AuthButton(
              label: _step == _steps - 1 ? '가입하고 시작하기' : '다음',
              loading: _loading,
              onTap: _stepValid ? _next : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _question(String title, String sub) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppColors.dark, height: 1.3, letterSpacing: -1)),
          const SizedBox(height: 8),
          Text(sub, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: AppColors.mid, height: 1.5)),
          const SizedBox(height: 28),
        ],
      );

  // ── 1. 이름 ──
  Widget _buildName() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _question('반가워요! 👋\n어떻게 불러드릴까요?', '요청을 올리면 사장님께 이 이름으로 보여요'),
        AuthField(
          controller: _nameCtrl,
          hint: '이름 또는 닉네임',
          focusNode: _nameFocus,
          autofocus: true,
          maxLength: 20,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _next(),
          status: _nameOk ? FieldStatus.ok : (_tried ? FieldStatus.error : FieldStatus.idle),
          helper: _tried && !_nameOk ? '이름을 입력해주세요' : null,
        ),
      ],
    );
  }

  // ── 2. 이메일 ──
  Widget _buildEmail() {
    final showError = _emailError != null || (_tried && !_emailOk);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _question('$_name님,\n이메일을 알려주세요', '로그인할 때 쓰고, 예약·결제 안내도 이 메일로 보내드려요'),
        AuthField(
          controller: _emailCtrl,
          hint: 'example@univ.ac.kr',
          focusNode: _emailFocus,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() => _emailError = null),
          onSubmitted: (_) => _next(),
          status: showError ? FieldStatus.error : (_emailOk ? FieldStatus.ok : FieldStatus.idle),
          helper: _emailError ?? (_tried && !_emailOk ? '이메일 형식을 확인해주세요' : null),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: ['@gmail.com', '@naver.com', '@kakao.com'].map((d) {
            return GestureDetector(
              onTap: () {
                final id = _emailCtrl.text.split('@').first.trim();
                setState(() {
                  _emailCtrl.text = '$id$d';
                  _emailCtrl.selection = TextSelection.collapsed(offset: _emailCtrl.text.length);
                  _emailError = null;
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(20)),
                child: Text(d, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  // ── 3. 비밀번호 ──
  Widget _buildPassword() {
    final eye = IconButton(
  tooltip: '비밀번호 표시',
      splashRadius: 18,
      onPressed: () => setState(() => _pwVisible = !_pwVisible),
      icon: Icon(_pwVisible ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20, color: AppColors.light),
    );
    final mismatch = _pwConfirmCtrl.text.isNotEmpty && !_pwMatch;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _question('비밀번호를\n만들어주세요', '8자 이상이면 돼요. 영문과 숫자를 섞으면 더 안전해요'),
        AuthField(
          controller: _pwCtrl,
          hint: '비밀번호',
          focusNode: _pwFocus,
          autofocus: true,
          obscure: !_pwVisible,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _pwConfirmFocus.requestFocus(),
          status: _tried && !_pwLenOk ? FieldStatus.error : FieldStatus.idle,
          suffix: eye,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _RuleChip(label: '8자 이상', ok: _pwLenOk),
            _RuleChip(label: '영문 포함', ok: _pwLetter),
            _RuleChip(label: '숫자 포함', ok: _pwDigit),
          ],
        ),
        const SizedBox(height: 20),
        AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: _pwLenOk ? 1 : 0.4,
          child: AuthField(
            controller: _pwConfirmCtrl,
            focusNode: _pwConfirmFocus,
            label: '한 번 더 입력해주세요',
            hint: '비밀번호 확인',
            obscure: !_pwVisible,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _next(),
            status: mismatch ? FieldStatus.error : (_pwMatch ? FieldStatus.ok : FieldStatus.idle),
            helper: mismatch ? '비밀번호가 서로 달라요' : null,
          ),
        ),
      ],
    );
  }

  // ── 4. 약관 ──
  Widget _buildTerms() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _question('거의 다 왔어요!\n약관에 동의해주세요', '필수 항목에 동의하면 바로 시작할 수 있어요'),
        GestureDetector(
          onTap: () => setState(() {
            final v = !_allAgreed;
            for (final k in _agreed.keys) {
              _agreed[k] = v;
            }
          }),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: _allAgreed ? AppColors.primary3 : AppColors.bg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _allAgreed ? AppColors.primary : Colors.transparent, width: 2),
            ),
            child: Row(
              children: [
                _Check(on: _allAgreed, size: 26),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('전체 동의하기', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.dark)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        for (final t in _terms)
          InkWell(
            onTap: () => setState(() => _agreed[t.$1] = !_agreed[t.$1]!),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 4, 12),
              child: Row(
                children: [
                  _Check(on: _agreed[t.$1]!, size: 22, light: true),
                  const SizedBox(width: 12),
                  Text(t.$2 ? '필수' : '선택',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: t.$2 ? AppColors.primary : AppColors.light)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(t.$3, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.dark)),
                  ),
                  IconButton(
                    splashRadius: 18,
                    tooltip: '약관 전문 보기',
                    onPressed: () => _showTerm(t.$3, t.$4, t.$1),
                    icon: const Icon(Icons.chevron_right_rounded, color: AppColors.light),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  void _showTerm(String title, String body, String key) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 22),
              Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.dark)),
              const SizedBox(height: 12),
              Text(body, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: AppColors.mid, height: 1.65)),
              const SizedBox(height: 22),
              AuthButton(
                label: '동의하기',
                onTap: () {
                  setState(() => _agreed[key] = true);
                  Navigator.pop(ctx);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════
// 부품
// ════════════════════════════════════════════════
class _Progress extends StatelessWidget {
  final int step;
  final int total;
  const _Progress({required this.step, required this.total});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Stack(
        children: [
          Container(height: 6, color: AppColors.bg),
          AnimatedFractionallySizedBox(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            widthFactor: (step + 1) / total,
            child: Container(
              height: 6,
              decoration: const BoxDecoration(gradient: LinearGradient(colors: [AppColors.primary, AppColors.purple2])),
            ),
          ),
        ],
      ),
    );
  }
}

class _RuleChip extends StatelessWidget {
  final String label;
  final bool ok;
  const _RuleChip({required this.label, required this.ok});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: ok ? AppColors.green3 : AppColors.bg, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ok ? Icons.check_rounded : Icons.circle_outlined, size: 13, color: ok ? AppColors.green : AppColors.light),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: ok ? AppColors.successGreen : AppColors.light)),
        ],
      ),
    );
  }
}

class _Check extends StatelessWidget {
  final bool on;
  final double size;
  final bool light;
  const _Check({required this.on, required this.size, this.light = false});

  @override
  Widget build(BuildContext context) {
    if (light) {
      return Icon(Icons.check_rounded, size: size, color: on ? AppColors.primary : AppColors.border);
    }
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: on ? AppColors.primary : AppColors.surface,
        shape: BoxShape.circle,
        border: Border.all(color: on ? AppColors.primary : AppColors.border, width: 2),
      ),
      child: Icon(Icons.check_rounded, size: size * 0.62, color: on ? Colors.white : AppColors.border),
    );
  }
}

/// 가입 완료 — 이름 불러주고, 앱 사용법 3단계를 짧게 소개
class _WelcomeView extends StatelessWidget {
  final String name;
  final VoidCallback onStart;
  const _WelcomeView({required this.name, required this.onStart});

  static const _howTo = [
    ('📝', '조건 올리기', '날짜·인원·예산만 적거나 AI 픽에 말하듯 적어요'),
    ('💌', '제안 비교하기', '사장님들이 먼저 가격을 보내요. 고르기만 하면 돼요'),
    ('✅', '예약·결제', '마음에 드는 제안을 수락하고 앱에서 바로 결제해요'),
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 16),
      // 작은 폰·큰 글씨에서는 안내 카드가 길어져 "시작하기" 버튼이 화면 밖으로 밀렸다(가입 직후 막힘).
      // 안내는 스크롤되고 버튼은 늘 아래에 보이게 한다
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: SingleChildScrollView(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 700),
            curve: Curves.elasticOut,
            builder: (_, v, child) => Transform.scale(scale: v, alignment: Alignment.centerLeft, child: child),
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: AppColors.yellowBg, borderRadius: BorderRadius.circular(24)),
              alignment: Alignment.center,
              child: const Text('🎉', style: TextStyle(fontSize: 38)),
            ),
          ),
          const SizedBox(height: 24),
          Text('$name님,\n환영해요!',
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: AppColors.dark, height: 1.25, letterSpacing: -1.2)),
          const SizedBox(height: 8),
          const Text('이제 모임 준비는 이렇게 해요', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w400, color: AppColors.mid)),
          const SizedBox(height: 28),
          for (var i = 0; i < _howTo.length; i++)
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 400 + i * 160),
              curve: Curves.easeOutCubic,
              builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 16), child: child)),
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(18)),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14)),
                      alignment: Alignment.center,
                      child: Text(_howTo[i].$1, style: const TextStyle(fontSize: 22)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${i + 1}. ${_howTo[i].$2}',
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
                          const SizedBox(height: 2),
                          Text(keepWords(_howTo[i].$3), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.mid, height: 1.4)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
          ))),
          const SizedBox(height: 12),
          AuthButton(label: 'SPACE HUB 시작하기', trailing: Icons.arrow_forward_rounded, onTap: onStart),
        ],
      ),
    );
  }
}
