import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/theme.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';
import 'main_navigation.dart';
import 'signup_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  // ✅ 정규식 캐싱 — 매 입력마다 재생성 방지
  static final _emailRegex = RegExp(r'^[\w-.]+@([\w-]+\.)+[\w-]{2,}$');

  final _emailCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  bool _pwVisible = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _pwCtrl.dispose();
    super.dispose();
  }

  void _login() async {
    final email = _emailCtrl.text.trim();
    final password = _pwCtrl.text;

    // ✅ 이메일 형식 검사
    if (!_emailRegex.hasMatch(email)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('이메일 형식을 확인해주세요'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: Duration(seconds: 2),
      ));
      return;
    }
    if (password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('비밀번호를 입력해주세요'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: Duration(seconds: 2),
      ));
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _isLoading = true);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    // ✅ ApiService.login — 백엔드 연동 포인트
    final success = await ApiService.login(email, password);

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (!success) {
      messenger.showSnackBar(const SnackBar(
        content: Text('이메일 또는 비밀번호가 올바르지 않아요'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: Duration(seconds: 2),
      ));
      return;
    }

    // ✅ 세션 정보 저장 (🔄 백엔드 연동 시 실제 token으로 교체)
    UserSession.instance.setUser(name: email.split('@').first, email: email, token: 'mock_token');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('session_name',  UserSession.instance.name);
    await prefs.setString('session_email', email);
    await prefs.setString('session_token', 'mock_token'); // 🔄 실제 JWT로 교체

    navigator.pushReplacement(
      MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false, // ✅ 로그인 화면에서 뒤로가기로 앱 이상 동작 방지
      child: Scaffold(
      backgroundColor: AppColors.surface,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.translucent,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 40, 24, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 로고
                RichText(
                  text: const TextSpan(
                    text: 'MT',
                    style: TextStyle(fontFamily: 'Nunito', fontSize: 36, fontWeight: FontWeight.w900, color: AppColors.primary, letterSpacing: -1),
                    children: [TextSpan(text: 'Hub', style: TextStyle(color: AppColors.dark))],
                  ),
                ),
                const SizedBox(height: 8),
                const Text('MT의 모든 것을 한 곳에서', style: TextStyle(fontSize: 15, color: AppColors.mid, fontWeight: FontWeight.w600)),
                const SizedBox(height: 48),
                const Text('로그인', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.dark)),
                const SizedBox(height: 24),

                // 이메일
                _buildInputLabel('이메일'),
                _buildTextField(_emailCtrl, '이메일을 입력하세요', false, TextInputType.emailAddress),
                const SizedBox(height: 14),

                // 비밀번호
                _buildInputLabel('비밀번호'),
                Container(
                  decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border, width: 1.5)),
                  child: TextField(
                    controller: _pwCtrl,
                    obscureText: !_pwVisible,
                    style: const TextStyle(fontSize: 14, color: AppColors.dark),
                    decoration: InputDecoration(
                      hintText: '비밀번호를 입력하세요',
                      hintStyle: const TextStyle(color: AppColors.light),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      suffixIcon: GestureDetector(
                        onTap: () => setState(() => _pwVisible = !_pwVisible),
                        child: Icon(_pwVisible ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: AppColors.light, size: 20),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () {
                      // ✅ StatefulBuilder로 분리 — Controller 수명을 시트 수명과 일치
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (ctx) => StatefulBuilder(
                          builder: (ctx, setSheetState) {
                            final emailCtrl = TextEditingController();
                            return Padding(
                          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
                          child: Container(
                            decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
                            padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
                                const SizedBox(height: 20),
                                const Text('비밀번호 찾기', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.dark)),
                                const SizedBox(height: 6),
                                const Text('가입한 이메일로 재설정 링크를 보내드려요', style: TextStyle(fontSize: 13, color: AppColors.mid, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 20),
                                Container(
                                  decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border, width: 1.5)),
                                  child: TextField(
                                    controller: emailCtrl,
                                    keyboardType: TextInputType.emailAddress,
                                    style: const TextStyle(fontSize: 14, color: AppColors.dark),
                                    decoration: const InputDecoration(
                                      hintText: '이메일 주소를 입력하세요',
                                      hintStyle: TextStyle(color: AppColors.light),
                                      prefixIcon: Icon(Icons.email_outlined, size: 18, color: AppColors.mid),
                                      border: InputBorder.none,
                                      contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 14),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                ElevatedButton(
                                  onPressed: () {
                                    // ✅ pop 전에 Controller 데이터 읽기 완료 후 안전하게 닫힘
                                    Navigator.pop(ctx);
                                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                                      content: Text('재설정 링크를 보냈어요! 이메일을 확인해주세요 📧'),
                                      behavior: SnackBarBehavior.floating,
                                      backgroundColor: AppColors.green,
                                      duration: Duration(seconds: 3),
                                    ));
                                  },
                                  style: ElevatedButton.styleFrom(
                                    minimumSize: const Size.fromHeight(52),
                                    backgroundColor: AppColors.primary,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                  ),
                                  child: const Text('재설정 링크 보내기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
                                ),
                              ],
                            ),
                          ),
                        );
                          },
                        ),
                      );
                    },
                    child: const Text('비밀번호 찾기', style: TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(height: 8),

                // 로그인 버튼
                ElevatedButton(
                  onPressed: _isLoading ? null : _login,
                  style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(54), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  child: _isLoading
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                      : const Text('로그인', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                ),
                const SizedBox(height: 16),

                // 소셜 로그인
                Row(
                  children: [
                    const Expanded(child: Divider(color: AppColors.border)),
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('간편 로그인', style: TextStyle(color: AppColors.light, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5))),
                    const Expanded(child: Divider(color: AppColors.border)),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // 카카오
                    SocialIconBtn(
                      assetPath: 'assets/icons/kakao.png',
                      shadowColor: const Color(0xFFFEE500),
                      label: '카카오',
                      iconScale: 0.75,
                      bgColor: const Color(0xFFFEE500),
                      onTap: () async {
                        final navigator = Navigator.of(context);
                        setState(() => _isLoading = true);
                        final ok = await ApiService.socialLogin('kakao');
                        if (!mounted) return;
                        setState(() => _isLoading = false);
                        if (ok) {
                          UserSession.instance.setUser(name: '카카오 사용자', email: '');
                          navigator.pushReplacement(MaterialPageRoute(builder: (_) => const MainNavigationScreen()));
                        }
                      },
                    ),
                    const SizedBox(width: 28),
                    // 네이버
                    SocialIconBtn(
                      assetPath: 'assets/icons/naver.png',
                      shadowColor: const Color(0xFF03C75A),
                      label: '네이버',
                      onTap: () async {
                        final navigator = Navigator.of(context);
                        setState(() => _isLoading = true);
                        final ok = await ApiService.socialLogin('naver');
                        if (!mounted) return;
                        setState(() => _isLoading = false);
                        if (ok) {
                          UserSession.instance.setUser(name: '네이버 사용자', email: '');
                          navigator.pushReplacement(MaterialPageRoute(builder: (_) => const MainNavigationScreen()));
                        }
                      },
                    ),
                    const SizedBox(width: 28),
                    // 구글
                    SocialIconBtn(
                      assetPath: 'assets/icons/google.png',
                      shadowColor: Colors.black,
                      label: 'Google',
                      iconScale: 0.58, // 투명 배경 PNG → 흰 원 위에 로고만
                      bgColor: Colors.white,
                      onTap: () async {
                        final navigator = Navigator.of(context);
                        setState(() => _isLoading = true);
                        final ok = await ApiService.socialLogin('google');
                        if (!mounted) return;
                        setState(() => _isLoading = false);
                        if (ok) {
                          UserSession.instance.setUser(name: 'Google 사용자', email: '');
                          navigator.pushReplacement(MaterialPageRoute(builder: (_) => const MainNavigationScreen()));
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // 회원가입
                Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('계정이 없으신가요?', style: TextStyle(fontSize: 13, color: AppColors.mid, fontWeight: FontWeight.w600)),
                      TextButton(
                        onPressed: () => Navigator.of(context).push(SlideRoute(page: const SignUpScreen())),
                        child: const Text('회원가입', style: TextStyle(fontSize: 13, color: AppColors.primary, fontWeight: FontWeight.w900)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      ), // Scaffold
    ); // PopScope
  }

  Widget _buildInputLabel(String label) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.mid)),
  );

  Widget _buildTextField(TextEditingController ctrl, String hint, bool obscure, [TextInputType? type]) => Container(
    margin: const EdgeInsets.only(bottom: 0),
    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border, width: 1.5)),
    child: TextField(
      controller: ctrl,
      obscureText: obscure,
      keyboardType: type,
      style: const TextStyle(fontSize: 14, color: AppColors.dark),
      decoration: InputDecoration(hintText: hint, hintStyle: const TextStyle(color: AppColors.light), border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
    ),
  );

}

// ── 회원가입 화면 ──────────────────────────────
