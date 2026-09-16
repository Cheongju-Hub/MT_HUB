import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/theme.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import 'main_navigation.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});
  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  // ✅ 정규식 캐싱 — 매 입력마다 재생성 방지
  static final _emailRegex = RegExp(r'^[\w-.]+@([\w-]+\.)+[\w-]{2,}$');

  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  final _pwConfirmCtrl = TextEditingController();
  bool _pwVisible = false;
  bool _agreeAll = false;
  bool _agreeService = false;
  bool _agreePrivacy = false;
  bool _agreeMarketing = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _nameCtrl.dispose(); _emailCtrl.dispose();
    _pwCtrl.dispose(); _pwConfirmCtrl.dispose();
    super.dispose();
  }

  void _toggleAll(bool val) => setState(() {
    _agreeAll = val;
    _agreeService = val;
    _agreePrivacy = val;
    _agreeMarketing = val;
  });

  void _updateAll() => setState(() {
    _agreeAll = _agreeService && _agreePrivacy && _agreeMarketing;
  });

  bool get _canSignUp => _nameCtrl.text.isNotEmpty
      && _emailRegex.hasMatch(_emailCtrl.text.trim())
      && _pwCtrl.text.length >= 8 && _pwCtrl.text == _pwConfirmCtrl.text
      && _agreeService && _agreePrivacy;

  void _signUp() async {
    FocusScope.of(context).unfocus();
    if (!_canSignUp) return;
    setState(() => _isLoading = true);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    final success = await ApiService.signUp(
      _nameCtrl.text.trim(),
      _emailCtrl.text.trim(),
      _pwCtrl.text,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (!success) {
      messenger.showSnackBar(const SnackBar(
        content: Text('회원가입에 실패했어요. 다시 시도해주세요'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: Duration(seconds: 2),
      ));
      return;
    }

    // ✅ ApiService.signUp이 가입 후 자동 로그인까지 처리해 UserSession에 실제 JWT를 세팅함
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('session_name',  UserSession.instance.name);
    await prefs.setString('session_email', UserSession.instance.email);
    await prefs.setString('session_token', UserSession.instance.token ?? '');
    if (UserSession.instance.userId != null) {
      await prefs.setInt('session_user_id', UserSession.instance.userId!);
    }
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.chevron_left, color: AppColors.mid, size: 26),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('회원가입', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
        centerTitle: true,
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        behavior: HitTestBehavior.translucent,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 이름
              _label('이름'), _input(_nameCtrl, '이름을 입력하세요'),
              const SizedBox(height: 14),
              // 이메일
              _label('이메일'), _input(_emailCtrl, '이메일을 입력하세요', type: TextInputType.emailAddress),
              const SizedBox(height: 14),
              // 비밀번호
              _label('비밀번호'),
              _pwInput(_pwCtrl, '비밀번호를 입력하세요 (8자 이상)'),
              const SizedBox(height: 14),
              // 비밀번호 확인
              _label('비밀번호 확인'),
              _pwInput(_pwConfirmCtrl, '비밀번호를 다시 입력하세요'),
              if (_pwCtrl.text.isNotEmpty && _pwCtrl.text.length < 8)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('비밀번호는 8자 이상이어야 해요', style: TextStyle(fontSize: 11, color: AppColors.orange, fontWeight: FontWeight.w700)),
                ),
              if (_pwConfirmCtrl.text.isNotEmpty && _pwCtrl.text != _pwConfirmCtrl.text)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('비밀번호가 일치하지 않아요', style: TextStyle(fontSize: 11, color: AppColors.orange, fontWeight: FontWeight.w700)),
                ),
              const SizedBox(height: 24),

              // 약관 동의
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border, width: 1.5)),
                child: Column(
                  children: [
                    // 전체 동의
                    GestureDetector(
                      onTap: () => _toggleAll(!_agreeAll),
                      behavior: HitTestBehavior.opaque,
                      child: Row(
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            width: 22, height: 22,
                            decoration: BoxDecoration(
                              color: _agreeAll ? AppColors.primary : AppColors.surface,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: _agreeAll ? AppColors.primary : AppColors.border, width: 1.5),
                            ),
                            child: _agreeAll ? const Icon(Icons.check, size: 14, color: Colors.white) : null,
                          ),
                          const SizedBox(width: 10),
                          const Text('전체 동의', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.dark)),
                        ],
                      ),
                    ),
                    const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider(color: AppColors.border)),
                    _agreeTile('서비스 이용약관 동의 (필수)', _agreeService, (v) { setState(() => _agreeService = v); _updateAll(); }),
                    const SizedBox(height: 8),
                    _agreeTile('개인정보 처리방침 동의 (필수)', _agreePrivacy, (v) { setState(() => _agreePrivacy = v); _updateAll(); }),
                    const SizedBox(height: 8),
                    _agreeTile('마케팅 정보 수신 동의 (선택)', _agreeMarketing, (v) { setState(() => _agreeMarketing = v); _updateAll(); }),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // 가입 버튼
              AnimatedOpacity(
                opacity: _canSignUp ? 1.0 : 0.45,
                duration: const Duration(milliseconds: 200),
                child: ElevatedButton(
                  onPressed: _canSignUp && !_isLoading ? _signUp : null,
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                    backgroundColor: AppColors.primary,
                    disabledBackgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: _isLoading
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                      : const Text('가입하기', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.mid)),
  );

  Widget _input(TextEditingController ctrl, String hint, {TextInputType? type}) => Container(
    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border, width: 1.5)),
    child: TextField(
      controller: ctrl,
      keyboardType: type,
      onChanged: (_) => setState(() {}),
      style: const TextStyle(fontSize: 14, color: AppColors.dark),
      decoration: InputDecoration(hintText: hint, hintStyle: const TextStyle(color: AppColors.light), border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
    ),
  );

  Widget _pwInput(TextEditingController ctrl, String hint) => Container(
    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border, width: 1.5)),
    child: TextField(
      controller: ctrl,
      obscureText: !_pwVisible,
      onChanged: (_) => setState(() {}),
      style: const TextStyle(fontSize: 14, color: AppColors.dark),
      decoration: InputDecoration(
        hintText: hint, hintStyle: const TextStyle(color: AppColors.light),
        border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        suffixIcon: GestureDetector(
          onTap: () => setState(() => _pwVisible = !_pwVisible),
          child: Icon(_pwVisible ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: AppColors.light, size: 20),
        ),
      ),
    ),
  );

  Widget _agreeTile(String label, bool value, ValueChanged<bool> onChanged) => GestureDetector(
    onTap: () => onChanged(!value),
    behavior: HitTestBehavior.opaque,
    child: Row(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 20, height: 20,
          decoration: BoxDecoration(
            color: value ? AppColors.primary : AppColors.surface,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: value ? AppColors.primary : AppColors.border, width: 1.5),
          ),
          child: value ? const Icon(Icons.check, size: 12, color: Colors.white) : null,
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.mid))),
      ],
    ),
  );
}

