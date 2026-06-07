import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';
import 'post_detail_page.dart';
import 'service_detail_page.dart';
import 'login_screen.dart';
import 'alarm_settings_page.dart';

class _ProfileEditSheet extends StatefulWidget {
  final String initialName;
  final String initialEmail;
  final void Function(String name, String email) onSaved;

  const _ProfileEditSheet({
    required this.initialName,
    required this.initialEmail,
    required this.onSaved,
  });

  @override
  // ignore: library_private_types_in_public_api
  State<_ProfileEditSheet> createState() => _ProfileEditSheetState();
}

class _ProfileEditSheetState extends State<_ProfileEditSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _emailCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
    _emailCtrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _nameCtrl.dispose(); // ✅ 위젯 소멸 시 자동 dispose
    _emailCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 20),
            const Text('프로필 수정', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
            const SizedBox(height: 20),
            const Text('이름', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
            const SizedBox(height: 6),
            _inputField(_nameCtrl),
            const SizedBox(height: 14),
            const Text('이메일', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
            const SizedBox(height: 6),
            _inputField(_emailCtrl, type: TextInputType.emailAddress),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  final name = _nameCtrl.text.trim();
                  final email = _emailCtrl.text.trim();
                  Navigator.pop(context);
                  widget.onSaved(
                    name.isEmpty ? widget.initialName : name,
                    email.isEmpty ? widget.initialEmail : email,
                  );
                },
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('저장하기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _inputField(TextEditingController ctrl, {TextInputType? type}) => Container(
    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border, width: 1.5)),
    child: TextField(
      controller: ctrl,
      keyboardType: type,
      style: const TextStyle(fontSize: 14, color: AppColors.dark),
      decoration: const InputDecoration(border: InputBorder.none, contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12)),
    ),
  );
}

class MyPage extends StatefulWidget {
  final Map<String, String>? newQuote;
  final Map<String, dynamic>? newReservation;
  final VoidCallback? onNavigateToSearch; // ✅ 찜 빈 상태 → 탐색탭
  final void Function(String hostName)? onNavigateToChat; // ✅ 찜 상세 → 채팅 바로 이동
  final String? initialSubPage; // ✅ 외부에서 서브페이지 지정 (예: 'quotes')
  const MyPage({super.key, this.newQuote, this.newReservation, this.onNavigateToSearch, this.onNavigateToChat, this.initialSubPage});

  @override
  State<MyPage> createState() => _MyPageState();
}

class _MyPageState extends State<MyPage> with AutomaticKeepAliveClientMixin {
  String? _subPage;
  PostData? _selectedQuotePost; // ✅ 견적 등록 후 바로 PostDetailPage 렌더링

  @override
  void initState() {
    super.initState();
    if (widget.initialSubPage != null) {
      _subPage = widget.initialSubPage;
    }
  }
  ServiceItem? _selectedWishItem; // ✅ 찜 목록 → 서비스 상세

  // ✅ 프로필 — UserSession 싱글톤에서 읽기
  String get _userName  => UserSession.instance.name;
  String get _userEmail => UserSession.instance.email;

  // ✅ kMyQuotes 전역 참조 — QuotePage 등록 시 실시간 반영
  List<Map<String, String>> get _quotes => kMyQuotes;
  final List<Map<String, dynamic>> _reviews = [
    {'service': '강원 프리미엄 독채 펜션', 'date': '2026.04.12', 'rating': 5.0, 'comment': '진짜 최고였어요! 바베큐 시설 완벽하고 수영장도 깨끗했어요.'},
    {'service': '서울↔가평 45인 관광버스', 'date': '2026.04.11', 'rating': 4.5, 'comment': '기사님 너무 친절하시고 차도 깨끗해요. 다음에도 꼭 이용할게요!'},
  ];
  final List<Map<String, String>> _pendingReviews = [
    {'service': 'MT 음향·조명 장비 렌탈', 'date': '2026.04.20'},
    {'service': '40명 케이터링 바베큐', 'date': '2026.04.10'},
  ];
  final List<Map<String, dynamic>> _reservations = [
    {'title': '강원 프리미엄 독채 펜션', 'date': '2026.04.10 — 04.12', 'people': '30명', 'price': '₩330,000', 'status': '완료', 'cat': '🏠 숙소', 'color': AppColors.primary},
    {'title': '서울↔가평 45인 관광버스', 'date': '2026.04.10', 'people': '45명', 'price': '₩650,000', 'status': '완료', 'cat': '🚌 버스', 'color': AppColors.blue},
    {'title': 'MT 음향·조명 장비 풀세트', 'date': '2026.04.20', 'people': '50명', 'price': '₩280,000', 'status': '완료', 'cat': '🎤 장비', 'color': AppColors.orange},
    {'title': '40명 바베큐 케이터링', 'date': '2026.04.10', 'people': '40명', 'price': '₩160,000', 'status': '완료', 'cat': '🍖 케이터링', 'color': AppColors.orange},
  ];

  void _showProfileEdit(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _ProfileEditSheet(
        initialName: _userName,
        initialEmail: _userEmail,
        onSaved: (name, email) {
          setState(() {
            UserSession.instance.name  = name;
            UserSession.instance.email = email;
          });
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('프로필이 수정됐어요! ✅'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.green,
            duration: Duration(seconds: 2),
          ));
        },
      ),
    );
  }

  @override
  bool get wantKeepAlive => true; // ✅ 탭 전환 시 상태 유지

    // Future<void> _fetchMyData() async {
    // 🔄 백엔드 연동 시:
    // final quotes = await ApiService.fetchMyQuotes();
    // final reservations = await ApiService.fetchMyReservations();
    // final reviews = await ApiService.fetchMyReviews();
    // setState(() { _quotes = quotes; _reservations = reservations; _reviews = reviews; });
    // }

  @override
  void didUpdateWidget(MyPage old) {
    super.didUpdateWidget(old);
    // ✅ initialSubPage 변화 감지 → _subPage 즉시 반영 + quotes면 최근 견적 PostDetailPage push
    if (widget.initialSubPage != null && widget.initialSubPage != old.initialSubPage) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // quotes로 이동 시 kPosts 최근 견적 바로 렌더링 (Navigator 없이)
        if (widget.initialSubPage == 'quotes' && kPosts.isNotEmpty) {
          setState(() {
            _subPage = 'quotes';
            _selectedQuotePost = kPosts.first;
          });
        } else {
          setState(() => _subPage = widget.initialSubPage);
        }
      });
    }
    if (widget.newQuote != null && widget.newQuote != old.newQuote) {
      // ✅ kMyQuotes는 _pushQuotePage에서 이미 insert됨 → 여기선 setState만
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
    if (widget.newReservation != null && widget.newReservation != old.newReservation) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _reservations.insert(0, widget.newReservation!);
          // ✅ 수락된 견적의 hostName과 매칭되는 _quotes 항목 → 상태 '완료'로 변경
          final hostName = widget.newReservation!['title'] as String? ?? '';
          for (int i = 0; i < _quotes.length; i++) {
            if (_quotes[i]['status'] == '모집중' &&
                (_quotes[i]['title'] ?? '').contains(hostName.split(' ').first)) {
              _quotes[i] = {..._quotes[i], 'status': '완료'};
              break;
            }
          }
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    // ✅ 서브페이지 분기
    if (_selectedQuotePost != null) {
      return PostDetailPage(
        post: _selectedQuotePost!,
        onBack: () => setState(() { _selectedQuotePost = null; _subPage = 'quotes'; }),
        onNavigateToQuote: () { setState(() { _selectedQuotePost = null; _subPage = null; }); widget.onNavigateToSearch?.call(); },
        onNavigateToChat: widget.onNavigateToChat,
      );
    }
    if (_subPage == 'quotes') return _buildQuoteListPage(context);
    if (_subPage == 'wishlist') return _buildWishlistPage(context);
    if (_subPage == 'reviews') return _buildReviewListPage(context);
    if (_subPage == 'reservations') return _buildReservationPage(context);

    // ✅ 찜 목록에서 서비스 상세 진입
    if (_selectedWishItem != null) {
      return ServiceDetailPage(
        item: _selectedWishItem!,
        onBack: () => setState(() { _selectedWishItem = null; _subPage = 'wishlist'; }),
        onRequestQuote: () {
          setState(() { _selectedWishItem = null; _subPage = null; });
          widget.onNavigateToSearch?.call(); // ✅ 탐색탭으로 이동 후 견적은 탐색에서 진행
        },
        onNavigateToChat: widget.onNavigateToChat, // ✅ 찜 상세 → 채팅 바로 이동
      );
    }
    if (_subPage == 'photos') return _buildPhotosPage(context);
    if (_subPage == 'editProfile') return _buildEditProfilePage(context);
    if (_subPage == 'changePw') return _buildChangePwPage(context);
    if (_subPage == 'alarmSettings') return _buildAlarmSettingsPage(context);
    if (_subPage == 'verify') return _buildVerifyPage(context);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: ListView(
        physics: const BouncingScrollPhysics(),
        children: [
          // ── 상단 프로필 헤더 ──────────────────────────
          Container(
            color: AppColors.surface,
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('마이페이지', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
                    GestureDetector(
                      onTap: () => showModalBottomSheet(
                        context: context,
                        backgroundColor: Colors.transparent,
                        builder: (ctx) => Container(
                          decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
                          padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2))),
                              const SizedBox(height: 20),
                              const Align(alignment: Alignment.centerLeft, child: Text('설정', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark))),
                              const SizedBox(height: 12),
                              _buildSettingsTile(ctx, Icons.dark_mode_outlined, '다크 모드', '준비 중'),
                              _buildSettingsTile(ctx, Icons.language_outlined, '언어 설정', '한국어'),
                              _buildSettingsTile(ctx, Icons.notifications_outlined, '알림 설정', '켜짐'),
                              _buildSettingsTile(ctx, Icons.lock_outline_rounded, '개인정보 처리방침', ''),
                              _buildSettingsTile(ctx, Icons.info_outline_rounded, '앱 버전', 'v1.0.0'),
                            ],
                          ),
                        ),
                      ),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12)),
                        child: const Icon(Icons.settings_outlined, color: AppColors.mid, size: 18),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    // 프로필 아바타
                    Stack(
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [AppColors.primary, AppColors.primary2],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Center(
                            child: Text(_userName.isNotEmpty ? _userName[0] : '?', style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              color: AppColors.green,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(_userName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.dark)),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(20)),
                                child: const Text('일반', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: AppColors.primary)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(_userEmail, style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          GestureDetector(
                            onTap: () => _showProfileEdit(context), // ✅ 실제 수정 다이얼로그
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.bg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.border, width: 1.5),
                              ),
                              child: const Text('프로필 수정', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.mid)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                // 활동 통계 요약
                ValueListenableBuilder<Set<String>>(
                  valueListenable: wishedServiceIds,
                  builder: (_, wished, _) {
                    final items = [
                      ('내 견적',  '${_quotes.length}건',  'quotes',        false),
                      ('찜 목록',  '${wished.length}개',   'wishlist',      false),
                      ('완료 예약', '${_reservations.where((r) => r['status']?.toString() == '완료').length}건', 'reservations', false),
                      ('작성 리뷰', '${_reviews.length}개', 'reviews',      false),
                    ];
                    return Container(
                      decoration: BoxDecoration(
                        color: AppColors.bg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border, width: 1.5),
                      ),
                      child: IntrinsicHeight(
                        child: Row(
                          children: [
                            for (int i = 0; i < items.length; i++) ...[
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => setState(() => _subPage = items[i].$3),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(vertical: 16),
                                    child: Column(
                                      children: [
                                        Text(items[i].$2,
                                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900,
                                            color: items[i].$4 ? AppColors.orange : AppColors.primary),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(items[i].$1,
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.mid),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              if (i < items.length - 1)
                                Container(width: 1, height: 40, color: AppColors.border),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // ── 보관함 ──────────────────────────────────
          ValueListenableBuilder<Set<String>>(
            valueListenable: wishedServiceIds,
            builder: (_, wished, _) => _buildSectionCard(
            title: '보관함',
            icon: Icons.bookmark_border_rounded,
            iconColor: AppColors.primary,
            children: [
              _buildMenuItem(icon: Icons.receipt_long_rounded, iconBg: AppColors.primary3, iconColor: AppColors.primary, label: '내 견적 요청', badge: '${_quotes.length}', onTap: () => setState(() => _subPage = 'quotes')),
              _buildMenuItem(icon: Icons.history_rounded, iconBg: AppColors.orangeBg, iconColor: AppColors.orange, label: '예약 내역', onTap: () => setState(() => _subPage = 'reservations')),
              _buildMenuItem(icon: Icons.favorite_border_rounded, iconBg: AppColors.pink.withAlpha(31), iconColor: AppColors.pink, label: '찜 목록', badge: '${wished.length}', onTap: () => setState(() => _subPage = 'wishlist')),
              _buildMenuItem(icon: Icons.photo_library_outlined, iconBg: AppColors.blue3, iconColor: AppColors.blue, label: '저장된 사진', onTap: () => setState(() => _subPage = 'photos')),
            ],
          ),
          ),

          const SizedBox(height: 10),

          // ── 리뷰 관리 ─────────────────────────────
          _buildSectionCard(
            title: '리뷰 관리',
            icon: Icons.star_border_rounded,
            iconColor:  AppColors.yellow,
            children: [
              _buildMenuItem(icon: Icons.rate_review_outlined, iconBg: AppColors.yellowBg, iconColor: AppColors.yellow, label: '작성한 리뷰', badge: '${_reviews.length}', onTap: () => setState(() => _subPage = 'reviews')),
              _buildMenuItem(icon: Icons.pending_actions_outlined, iconBg: AppColors.green3, iconColor: AppColors.green, label: '리뷰 작성 대기', badge: '${_pendingReviews.length}', badgeColor: AppColors.orange),
            ],
          ),

          const SizedBox(height: 10),

          // ── 회원정보 ───────────────────────────────
          _buildSectionCard(
            title: '회원정보',
            icon: Icons.manage_accounts_outlined,
            iconColor: AppColors.mid,
            children: [
              _buildMenuItem(icon: Icons.person_outline_rounded, iconBg: AppColors.bg, iconColor: AppColors.mid, label: '회원정보 수정', onTap: () => setState(() => _subPage = 'editProfile')),
              _buildMenuItem(icon: Icons.lock_outline_rounded, iconBg: AppColors.bg, iconColor: AppColors.mid, label: '비밀번호 변경', onTap: () => setState(() => _subPage = 'changePw')),
              _buildMenuItem(icon: Icons.notifications_outlined, iconBg: AppColors.bg, iconColor: AppColors.mid, label: '알림 설정', onTap: () => setState(() => _subPage = 'alarmSettings')),
              _buildMenuItem(icon: Icons.security_outlined, iconBg: AppColors.bg, iconColor: AppColors.mid, label: '본인 인증', onTap: () => setState(() => _subPage = 'verify')),
            ],
          ),

          const SizedBox(height: 10),

          // ── 고객지원 ───────────────────────────────
          _buildSectionCard(
            title: '고객지원',
            icon: Icons.support_agent_outlined,
            iconColor: AppColors.mid,
            children: [
              _buildMenuItem(icon: Icons.help_outline_rounded, iconBg: AppColors.bg, iconColor: AppColors.mid, label: '자주 묻는 질문'),
              _buildMenuItem(icon: Icons.chat_outlined, iconBg: AppColors.bg, iconColor: AppColors.mid, label: '1:1 문의'),
              _buildMenuItem(icon: Icons.info_outline_rounded, iconBg: AppColors.bg, iconColor: AppColors.mid, label: '서비스 이용약관'),
            ],
          ),

          const SizedBox(height: 10),

          // ── 로그아웃 ───────────────────────────────
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 18),
            child: OutlinedButton(
              onPressed: () { showDialog(context: context, builder: (ctx) => AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: const Text('로그아웃', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              content: const Text('정말 로그아웃 하시겠어요?', style: TextStyle(fontSize: 14, color: AppColors.mid)),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700))),
                TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    UserSession.instance.clear(); // ✅ 세션 + 찜 전역 초기화
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                      (_) => false,
                    );
                  },
                  child: const Text('로그아웃', style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w900)),
                ),
              ],
            )); },
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                side: const BorderSide(color: AppColors.border, width: 1.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('로그아웃', style: TextStyle(color: AppColors.mid, fontSize: 14, fontWeight: FontWeight.w700)),
            ),
          ),

          const SizedBox(height: 8),

          Center(
            child: TextButton(
              onPressed: () { showDialog(context: context, builder: (ctx) => AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: const Text('회원 탈퇴', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: AppColors.orange)),
              content: const Text('탈퇴하면 모든 데이터가 삭제되며 복구할 수 없어요.\n정말 탈퇴하시겠어요?', style: TextStyle(fontSize: 13, color: AppColors.mid, height: 1.6)),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700))),
                TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    UserSession.instance.clear(); // ✅ 탈퇴 시 세션 + 찜 초기화
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                      (_) => false,
                    );
                  },
                  child: const Text('탈퇴하기', style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w900)),
                ),
              ],
            )); },
              child: const Text('회원 탈퇴', style: TextStyle(fontSize: 12, color: AppColors.light, fontWeight: FontWeight.w600)),
            ),
          ),

          const SizedBox(height: 30),
        ],
      ),
    );
  }



  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required Color iconColor,
    required List<Widget> children,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(
              children: [
                Icon(icon, size: 15, color: iconColor),
                const SizedBox(width: 6),
                Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.mid, letterSpacing: 0.2)),
              ],
            ),
          ),
          ...children,
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  Widget _buildMenuItem({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String label,
    String? badge,
    Color? badgeColor,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap ?? () => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$label 기능은 곧 추가될 예정이에요 🔜'), behavior: SnackBarBehavior.floating, backgroundColor: AppColors.primary, duration: const Duration(seconds: 2)),
      ),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark)),
            ),
            if (badge != null)
              Container(
                margin: const EdgeInsets.only(right: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (badgeColor ?? AppColors.primary).withAlpha(31),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  badge,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: badgeColor ?? AppColors.primary),
                ),
              ),
            const Icon(Icons.chevron_right, size: 18, color: AppColors.light),
          ],
        ),
      ),
    );
  }
  Widget _buildSettingsTile(BuildContext ctx, IconData icon, String label, String value) {
    return GestureDetector(
      onTap: () {
        Navigator.pop(ctx);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$label 기능은 곧 추가될 예정이에요 🔜'), behavior: SnackBarBehavior.floating, backgroundColor: AppColors.primary, duration: const Duration(seconds: 2)),
        );
      },
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(width: 36, height: 36, decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(10)), child: Icon(icon, size: 18, color: AppColors.mid)),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.dark))),
            if (value.isNotEmpty) Text(value, style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, size: 16, color: AppColors.light),
          ],
        ),
      ),
    );
  }

  // ════════════════════════════════
  // 서브페이지들
  // ════════════════════════════════

  Widget _buildSubPageHeader(BuildContext context, String title) {
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.fromLTRB(4, 8, 18, 8),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left, color: AppColors.mid, size: 26),
            onPressed: () => setState(() => _subPage = null),
          ),
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
        ],
      ),
    );
  }

  // ── 내 견적 요청 목록 ──────────────────────────
  Widget _buildQuoteListPage(BuildContext context) {
    final quotes = _quotes; // ✅ State 필드 참조
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            _buildSubPageHeader(context, '내 견적 요청'),
            Container(height: 1, color: AppColors.border),
            Expanded(
              child: ListView.builder(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.all(18),
                itemCount: quotes.length,
                itemBuilder: (ctx, i) {
                  final q = quotes[i];
                  final isDone = q['status']?.toString() == '완료';
                  final canDelete = !isDone;
                  return Dismissible(
                    key: Key('quote_$i'),
                    direction: canDelete ? DismissDirection.endToStart : DismissDirection.none,
                    background: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(color: AppColors.orange.withAlpha(38), borderRadius: BorderRadius.circular(16)),
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.delete_outline_rounded, color: AppColors.orange, size: 24),
                          SizedBox(height: 4),
                          Text('취소', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.orange)),
                        ],
                      ),
                    ),
                    confirmDismiss: (_) async => await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        title: const Text('견적 취소', style: TextStyle(fontWeight: FontWeight.w900)),
                        content: const Text('이 견적 요청을 취소할까요?\n취소 후 복구가 불가능해요.', style: TextStyle(fontSize: 13, color: AppColors.mid)),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('아니요', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700))),
                          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('취소하기', style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w900))),
                        ],
                      ),
                    ) ?? false,
                    onDismissed: (_) => setState(() => _quotes.removeAt(i)),
                    child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border, width: 1.5),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isDone ? AppColors.bg : AppColors.green3,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(q['status']!, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: isDone ? AppColors.light : AppColors.green)),
                            ),
                            const SizedBox(width: 8),
                            Text(q['cat']!, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                            const Spacer(),
                            Text(q['date']!, style: const TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600)),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(q['title']!, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(8)),
                              child: Text('💰 ${q['budget']}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.mid)),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(8)),
                              child: Text('견적 ${q['bids']}개', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.primary)),
                            ),
                            const Spacer(),
                            // ✅ 모집중 → PostDetailPage(bids) 직접 진입
                            if (q['status'] == '모집중')
                              GestureDetector(
                                onTap: () {
                                  // 제목 매칭으로 kPosts에서 찾기
                                  final post = kPosts.where((p) => p.title == q['title']).firstOrNull;
                                  if (post != null) {
                                    setState(() {
                                      _subPage = null;
                                      _selectedWishItem = null;
                                    });
                                    // PostDetailPage push
                                    Navigator.of(context).push(SlideRoute(page: PostDetailPage(
                                      post: post,
                                      onBack: () => Navigator.pop(context),
                                      onNavigateToQuote: () {
                                        Navigator.pop(context);
                                        widget.onNavigateToSearch?.call();
                                      },
                                      onNavigateToChat: widget.onNavigateToChat,
                                    )));
                                  } else {
                                    // 매칭 실패 시 탐색탭
                                    setState(() => _subPage = null);
                                    widget.onNavigateToSearch?.call();
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text('견적 ${q['bids']}개 확인', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
                                      const SizedBox(width: 4),
                                      const Icon(Icons.arrow_forward_rounded, size: 12, color: Colors.white),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ), // Container (Dismissible child)
                  ); // Dismissible
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── 찜 목록 ────────────────────────────────────
  Widget _buildWishlistPage(BuildContext context) {
    // ✅ ValueNotifier 기반 실제 찜 목록
    return ValueListenableBuilder<Set<String>>(
      valueListenable: wishedServiceIds,
      builder: (_, wished, _) {
        final wishes = kServices.where((s) => wished.contains(s.id)).toList();
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            _buildSubPageHeader(context, '찜 목록'),
            Container(height: 1, color: AppColors.border),
            Expanded(
              child: wishes.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 64, height: 64,
                            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border, width: 1.5)),
                            child: const Icon(Icons.favorite_border_rounded, size: 28, color: AppColors.light),
                          ),
                          const SizedBox(height: 14),
                          const Text('찜한 서비스가 없어요', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark)),
                          const SizedBox(height: 4),
                          const Text('마음에 드는 서비스를 찜해보세요!', style: TextStyle(fontSize: 12, color: AppColors.mid)),
                          const SizedBox(height: 20),
                          ElevatedButton(
                            onPressed: () {
                              setState(() => _subPage = null);
                              widget.onNavigateToSearch?.call();
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                            ),
                            child: const Text('탐색하러 가기 →', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.all(18),
                      itemCount: wishes.length,
                      itemBuilder: (ctx, i) {
                        final s = wishes[i];
                        return GestureDetector(
                          onTap: () => setState(() { _selectedWishItem = s; _subPage = null; }),
                          child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border, width: 1.5)),
                          child: Row(
                            children: [
                              Hero(
                                tag: 'service_thumb_${s.id}',
                                child: Container(
                                width: 80, height: 80,
                                decoration: BoxDecoration(
                                  color: s.tagColor.withAlpha(31),
                                  borderRadius: const BorderRadius.only(topLeft: Radius.circular(14), bottomLeft: Radius.circular(14)),
                                ),
                                child: Center(child: Icon(s.icon, color: s.tagColor, size: 30)),
                                ),
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(s.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark), maxLines: 1, overflow: TextOverflow.ellipsis),
                                      const SizedBox(height: 4),
                                      Row(children: [const Icon(Icons.location_on_rounded, size: 11, color: AppColors.light), const SizedBox(width: 2), Text(s.location, style: const TextStyle(fontSize: 11, color: AppColors.mid))]),
                                      const SizedBox(height: 8),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(s.price, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.primary)),
                                          Row(children: [const Icon(Icons.star_rounded, size: 12, color: AppColors.yellow), const SizedBox(width: 2), Text(s.score, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.dark))]),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              // ✅ 찜 해제 버튼
                              GestureDetector(
                                onTap: () {
                                  final next = Set<String>.from(wishedServiceIds.value)..remove(s.id);
                                  wishedServiceIds.value = next;
                                  ApiService.removeWish(s.id);
                                },
                                child: const Padding(
                                  padding: EdgeInsets.only(right: 12),
                                  child: Icon(Icons.favorite, color: AppColors.pink, size: 20),
                                ),
                              ),
                            ],
                          ),
                        ), // Container
                        ); // GestureDetector — 상세 진입
                      },
                    ),
            ),
          ],
        ),
      ),
    );
      }, // ValueListenableBuilder builder
    ); // ValueListenableBuilder
  }

  // ── 작성한 리뷰 목록 ───────────────────────────
  Widget _buildReviewListPage(BuildContext context) {
    final reviews = _reviews;
    final pending = _pendingReviews;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            _buildSubPageHeader(context, '리뷰 관리'),
            Container(height: 1, color: AppColors.border),
            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.all(18),
                children: [
                  // ── 리뷰 대기 섹션 — 눈에 잘 띄게 상단에 ──
                  if (pending.isNotEmpty) ...[
                    Row(
                      children: [
                        const Text('리뷰 작성 대기', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.dark)),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: AppColors.orange.withAlpha(38), borderRadius: BorderRadius.circular(8)),
                          child: Text('${pending.length}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.orange)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ...pending.map((p) => Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.orange.withAlpha(102), width: 1.5),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40, height: 40,
                            decoration: BoxDecoration(color: AppColors.yellowBg, borderRadius: BorderRadius.circular(12)),
                            child: const Icon(Icons.rate_review_outlined, size: 18, color: AppColors.yellow),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p['service']!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark), maxLines: 1, overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 3),
                                Text(p['date']!, style: const TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            onPressed: () => _showReviewSheet(context, p['service']!),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              elevation: 0,
                            ),
                            child: const Text('리뷰 쓰기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
                          ),
                        ],
                      ),
                    )),
                    const SizedBox(height: 20),
                  ],

                  // ── 작성한 리뷰 섹션 ──
                  Row(
                    children: [
                      const Text('작성한 리뷰', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.dark)),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(8)),
                        child: Text('${reviews.length}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.primary)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (reviews.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Column(
                        children: [
                          Container(
                            width: 56, height: 56,
                            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border, width: 1.5)),
                            child: const Icon(Icons.star_border_rounded, size: 26, color: AppColors.light),
                          ),
                          const SizedBox(height: 12),
                          const Text('아직 작성한 리뷰가 없어요', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.mid)),
                        ],
                      ),
                    )
                  else
                    ...reviews.asMap().entries.map((entry) {
                      final r = entry.value;
                      final rating = (r['rating'] as num?)?.toDouble() ?? 0;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border, width: 1.5),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 36, height: 36,
                                  decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(10)),
                                  child: const Icon(Icons.home_work_rounded, size: 16, color: AppColors.primary),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(r['service'] as String, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark), maxLines: 1, overflow: TextOverflow.ellipsis),
                                ),
                                Text(r['date'] as String, style: const TextStyle(fontSize: 10, color: AppColors.light, fontWeight: FontWeight.w600)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(children: [
                              ...List.generate(5, (i) => Icon(
                                i < rating.floor() ? Icons.star_rounded : (i < rating ? Icons.star_half_rounded : Icons.star_border_rounded),
                                size: 16, color: AppColors.yellow,
                              )),
                              const SizedBox(width: 6),
                              Text(
                                ['', '아쉬웠어요', '그저 그랬어요', '괜찮았어요', '좋았어요', '최고였어요!'][rating.round().clamp(0, 5)],
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: rating >= 4 ? AppColors.green : rating == 3 ? AppColors.mid : AppColors.orange),
                              ),
                            ]),
                            const SizedBox(height: 8),
                            Text(r['comment'] as String, style: const TextStyle(fontSize: 12, color: AppColors.mid, height: 1.6, fontWeight: FontWeight.w500)),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── 리뷰 작성 바텀시트 ────────────────────────
  void _showReviewSheet(BuildContext context, String serviceName) {
    int rating = 0;
    final reviewCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            decoration: const BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 20),
                Text(serviceName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                const Text('이용하신 서비스는 어떠셨나요?', style: TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
                const SizedBox(height: 16),
                // 별점
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(5, (i) => GestureDetector(
                      onTap: () => setModalState(() => rating = i + 1),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Icon(
                          i < rating ? Icons.star_rounded : Icons.star_border_rounded,
                          size: 40,
                          color: i < rating ? AppColors.yellow : AppColors.border,
                        ),
                      ),
                    )),
                  ),
                ),
                if (rating > 0)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        ['', '아쉬웠어요', '그저 그랬어요', '괜찮았어요', '좋았어요', '최고였어요!'][rating],
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: rating >= 4 ? AppColors.green : rating == 3 ? AppColors.mid : AppColors.orange),
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                // 리뷰 텍스트
                Container(
                  decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border, width: 1.5)),
                  child: TextField(
                    controller: reviewCtrl,
                    maxLines: 4,
                    maxLength: 300,
                    style: const TextStyle(fontSize: 13, color: AppColors.dark, height: 1.6),
                    decoration: const InputDecoration(
                      hintText: '솔직한 후기를 남겨주세요 (선택)',
                      hintStyle: TextStyle(fontSize: 13, color: AppColors.light),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.all(13),
                      counterStyle: TextStyle(fontSize: 10, color: AppColors.light),
                    ),
                    onChanged: (_) => setModalState(() {}),
                  ),
                ),
                const SizedBox(height: 16),
                AnimatedOpacity(
                  opacity: rating > 0 ? 1.0 : 0.45,
                  duration: const Duration(milliseconds: 200),
                  child: ElevatedButton(
                    onPressed: rating > 0
                        ? () {
                            Navigator.pop(ctx);
                            // ✅ _reviews에 추가 + _pendingReviews에서 제거
                            setState(() {
                              _reviews.add({
                                'service': serviceName,
                                'date': DateTime.now().toString().substring(0, 10).replaceAll('-', '.'),
                                'rating': rating.toDouble(), // ✅ Map<String,Object> 타입 맞춤
                                'comment': reviewCtrl.text.trim().isNotEmpty ? reviewCtrl.text.trim() : '별점만 남겼어요',
                              });
                              _pendingReviews.removeWhere((p) => p['service'] == serviceName);
                            });
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                              content: Text('리뷰가 등록됐어요! ⭐ 감사합니다'),
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: AppColors.green,
                              duration: Duration(seconds: 2),
                            ));
                          }
                        : null,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      backgroundColor: AppColors.primary,
                      disabledBackgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('리뷰 등록하기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() => reviewCtrl.dispose());
  }

  // ── 예약 내역 ──────────────────────────────────
  Widget _buildReservationPage(BuildContext context) {
    final reservations = _reservations; // ✅ State 필드

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            _buildSubPageHeader(context, '예약 내역'),
            Container(height: 1, color: AppColors.border),
            Expanded(
              child: reservations.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 64, height: 64,
                            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border, width: 1.5)),
                            child: const Icon(Icons.calendar_today_outlined, size: 28, color: AppColors.light),
                          ),
                          const SizedBox(height: 14),
                          const Text('예약 내역이 없어요', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark)),
                          const SizedBox(height: 4),
                          const Text('첫 MT를 계획해보세요!', style: TextStyle(fontSize: 12, color: AppColors.mid)),
                        ],
                      ),
                    )
                  : ListView.builder(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.all(18),
                      itemCount: reservations.length,
                      itemBuilder: (ctx, i) {
                        final r = reservations[i];
                        final color = (r['color'] is Color ? r['color'] : AppColors.primary) as Color;
                        // ✅ cat 필드에서 이모지만 추출 ('🏠 숙소' → '🏠')
                        final catRaw = r['cat'] as String? ?? '📋';
                        final catEmoji = catRaw.split(' ').first;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.border, width: 1.5),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                            children: [
                              Container(
                                width: 48, height: 48,
                                decoration: BoxDecoration(color: color.withAlpha(31), borderRadius: BorderRadius.circular(14)),
                                child: Center(child: Text(catEmoji, style: const TextStyle(fontSize: 24))),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(r['title'] as String, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        const Icon(Icons.calendar_today_outlined, size: 11, color: AppColors.light),
                                        const SizedBox(width: 4),
                                        Text(r['date'] as String, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Text(r['people'] as String, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                                        const SizedBox(width: 8),
                                        Text(r['price'] as String, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.primary)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: (r['status']?.toString() == '완료') ? AppColors.green3 : AppColors.primary3,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  r['status']?.toString() ?? '완료',
                                  style: TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.w800,
                                    color: (r['status']?.toString() == '완료') ? AppColors.green : AppColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                            ], // Column children end
                          ), // Column end
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ── 저장된 사진 ────────────────────────────────
    Widget _buildPhotosPage(BuildContext context) {
    // ✅ 예약 내역 기반 동적 사진 목록 생성
    final photos = [
      ..._reservations.map((r) => {
        'label': r['title']?.toString() ?? 'MT 사진',
        'color': r['color'] ?? AppColors.primary,
        'icon': Icons.photo_camera_rounded,
        'date': r['date']?.toString() ?? '',
      }),
      // 🔄 실제: ApiService.fetchPhotos() 결과
    ];

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            _buildSubPageHeader(context, '저장된 사진'),
            Container(height: 1, color: AppColors.border),
            Expanded(
              child: photos.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 64, height: 64,
                            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border, width: 1.5)),
                            child: const Icon(Icons.photo_library_outlined, size: 28, color: AppColors.light),
                          ),
                          const SizedBox(height: 14),
                          const Text('저장된 사진이 없어요', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark)),
                          const SizedBox(height: 4),
                          const Text('서비스 상세에서 사진을 저장해보세요!', style: TextStyle(fontSize: 12, color: AppColors.mid)),
                        ],
                      ),
                    )
                  : GridView.builder(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                        childAspectRatio: 1,
                      ),
                      itemCount: photos.length,
                      itemBuilder: (ctx, i) {
                        final p = photos[i];
                        final color = (p['color'] is Color ? p['color'] : AppColors.primary) as Color;
                        final icon = p['icon'] as IconData;
                        return GestureDetector(
                          onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('사진 상세보기는 곧 추가될 예정이에요 🔜'), behavior: SnackBarBehavior.floating, backgroundColor: AppColors.primary, duration: const Duration(seconds: 2)),
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              color: color.withAlpha(31),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: color.withAlpha(51), width: 1.5),
                            ),
                            child: Stack(
                              children: [
                                Center(child: Icon(icon, size: 32, color: color.withAlpha(153))),
                                Positioned(
                                  bottom: 0, left: 0, right: 0,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: color.withAlpha(204),
                                      borderRadius: const BorderRadius.only(bottomLeft: Radius.circular(12), bottomRight: Radius.circular(12)),
                                    ),
                                    child: Text(p['label'] as String, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ── 회원정보 수정 ───────────────────────────────
  Widget _buildEditProfilePage(BuildContext context) {
    final nameCtrl = TextEditingController(text: _userName);
    final emailCtrl = TextEditingController(text: _userEmail);
    final phoneCtrl = TextEditingController(text: UserSession.instance.phone);
    final birthCtrl = TextEditingController(text: UserSession.instance.birth);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            _buildSubPageHeader(context, '회원정보 수정'),
            Container(height: 1, color: AppColors.border),
            Expanded(
              child: GestureDetector(
                onTap: () => FocusScope.of(context).unfocus(),
                behavior: HitTestBehavior.translucent,
                child: ListView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.all(18),
                  children: [
                    // 프로필 아바타
                    Center(
                      child: Stack(
                        children: [
                          Container(
                            width: 80, height: 80,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(colors: [AppColors.primary, AppColors.primary2], begin: Alignment.topLeft, end: Alignment.bottomRight),
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Center(child: Text(_userName.isNotEmpty ? _userName[0] : '?', style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900))),
                          ),
                          Positioned(
                            right: 0, bottom: 0,
                            child: Container(
                              width: 26, height: 26,
                              decoration: BoxDecoration(color: AppColors.primary, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                              child: const Icon(Icons.camera_alt_rounded, size: 14, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Center(child: Text('사진 변경', style: TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w700))),
                    const SizedBox(height: 24),

                    _buildEditField('이름', nameCtrl, Icons.person_outline_rounded, TextInputType.name),
                    _buildEditField('이메일', emailCtrl, Icons.email_outlined, TextInputType.emailAddress),
                    _buildEditField('전화번호', phoneCtrl, Icons.phone_outlined, TextInputType.phone),
                    _buildEditField('생년월일', birthCtrl, Icons.cake_outlined, TextInputType.datetime, readOnly: true),

                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: AppColors.blue3, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.blue2, width: 1.5)),
                      child: const Row(
                        children: [
                          Icon(Icons.info_outline_rounded, size: 14, color: AppColors.blue),
                          SizedBox(width: 8),
                          Expanded(child: Text('이름·생년월일은 본인 인증 후 변경할 수 있어요.', style: TextStyle(fontSize: 11, color: AppColors.blueDeep, fontWeight: FontWeight.w600, height: 1.5))),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    ElevatedButton(
                      onPressed: () {
                        setState(() {
                          UserSession.instance.name  = nameCtrl.text.trim().isNotEmpty ? nameCtrl.text.trim() : UserSession.instance.name;
                          UserSession.instance.email = emailCtrl.text.trim().isNotEmpty ? emailCtrl.text.trim() : UserSession.instance.email;
                          UserSession.instance.phone = phoneCtrl.text.trim().isNotEmpty ? phoneCtrl.text.trim() : UserSession.instance.phone;
                          UserSession.instance.birth = birthCtrl.text.trim().isNotEmpty ? birthCtrl.text.trim() : UserSession.instance.birth;
                          ApiService.updateProfile({ // 🔄 PATCH /users/me
                            'name': UserSession.instance.name,
                            'phone': UserSession.instance.phone,
                            'birth': UserSession.instance.birth,
                          });
                          _subPage = null;
                        });
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text('회원정보가 수정됐어요! ✅'),
                          behavior: SnackBarBehavior.floating,
                          backgroundColor: AppColors.green,
                          duration: Duration(seconds: 2),
                        ));
                        nameCtrl.dispose(); emailCtrl.dispose(); phoneCtrl.dispose(); birthCtrl.dispose();
                      },
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('저장하기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEditField(String label, TextEditingController ctrl, IconData icon, TextInputType type, {bool readOnly = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.mid)),
        ),
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: readOnly ? AppColors.bg : AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border, width: 1.5),
          ),
          child: TextField(
            controller: ctrl,
            keyboardType: type,
            readOnly: readOnly,
            style: TextStyle(fontSize: 13, color: readOnly ? AppColors.light : AppColors.dark, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              prefixIcon: Icon(icon, size: 18, color: readOnly ? AppColors.light : AppColors.mid),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
            ),
          ),
        ),
      ],
    );
  }

  // ── 비밀번호 변경 ───────────────────────────────
  Widget _buildChangePwPage(BuildContext context) {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    bool obscureCurrent = true;
    bool obscureNew = true;
    bool obscureConfirm = true;

    return StatefulBuilder(
      builder: (context, setPageState) => Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: Column(
            children: [
              _buildSubPageHeader(context, '비밀번호 변경'),
              Container(height: 1, color: AppColors.border),
              Expanded(
                child: GestureDetector(
                  onTap: () => FocusScope.of(context).unfocus(),
                  behavior: HitTestBehavior.translucent,
                  child: ListView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.all(18),
                    children: [
                      const SizedBox(height: 8),
                      _buildPwField('현재 비밀번호', currentCtrl, obscureCurrent,
                        onToggle: () => setPageState(() => obscureCurrent = !obscureCurrent),
                        onChanged: () => setPageState(() {})),
                      const SizedBox(height: 4),
                      _buildPwField('새 비밀번호', newCtrl, obscureNew,
                        onToggle: () => setPageState(() => obscureNew = !obscureNew),
                        onChanged: () => setPageState(() {})),
                      const SizedBox(height: 4),
                      _buildPwField('새 비밀번호 확인', confirmCtrl, obscureConfirm,
                        onToggle: () => setPageState(() => obscureConfirm = !obscureConfirm),
                        onChanged: () => setPageState(() {})),
                      // 불일치 메시지
                      if (confirmCtrl.text.isNotEmpty && newCtrl.text != confirmCtrl.text)
                        const Padding(
                          padding: EdgeInsets.only(top: 6, bottom: 2),
                          child: Text('비밀번호가 일치하지 않아요', style: TextStyle(fontSize: 11, color: AppColors.orange, fontWeight: FontWeight.w700)),
                        ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border, width: 1.5)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('비밀번호 조건', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
                            const SizedBox(height: 8),
                            _PwCondItem('영문 포함', checked: newCtrl.text.contains(RegExp(r'[a-zA-Z]'))),
                            _PwCondItem('숫자 포함', checked: newCtrl.text.contains(RegExp(r'[0-9]'))),
                            _PwCondItem('8자 이상', checked: newCtrl.text.length >= 8),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      AnimatedOpacity(
                        opacity: currentCtrl.text.isNotEmpty && newCtrl.text.length >= 8 && newCtrl.text == confirmCtrl.text ? 1.0 : 0.45,
                        duration: const Duration(milliseconds: 200),
                        child: ElevatedButton(
                        onPressed: currentCtrl.text.isNotEmpty && newCtrl.text.length >= 8 && newCtrl.text == confirmCtrl.text
                            ? () {
                                setState(() => _subPage = null);
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                                  content: Text('비밀번호가 변경됐어요! 🔐'),
                                  behavior: SnackBarBehavior.floating,
                                  backgroundColor: AppColors.green,
                                  duration: Duration(seconds: 2),
                                ));
                                currentCtrl.dispose(); newCtrl.dispose(); confirmCtrl.dispose();
                              }
                            : null,
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          backgroundColor: AppColors.primary,
                          disabledBackgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: const Text('변경하기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
                      ), // ElevatedButton
                      ), // AnimatedOpacity
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPwField(String label, TextEditingController ctrl, bool obscure, {required VoidCallback onToggle, required VoidCallback onChanged}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.mid)),
        ),
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border, width: 1.5)),
          child: TextField(
            controller: ctrl,
            obscureText: obscure,
            onChanged: (_) => onChanged(), // ✅ setPageState 콜백 — _MyPageState 전체 rebuild 방지
            style: const TextStyle(fontSize: 13, color: AppColors.dark),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18, color: AppColors.mid),
              suffixIcon: GestureDetector(
                onTap: onToggle,
                child: Icon(obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18, color: AppColors.light),
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
            ),
          ),
        ),
      ],
    );
  }

  // ── 알림 설정 ───────────────────────────────────
  Widget _buildAlarmSettingsPage(BuildContext context) {
    return AlarmSettingsPage(onBack: () => setState(() => _subPage = null));
  }

  // ── 본인 인증 ───────────────────────────────────
  Widget _buildVerifyPage(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            _buildSubPageHeader(context, '본인 인증'),
            Container(height: 1, color: AppColors.border),
            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.all(18),
                children: [
                  const SizedBox(height: 24),
                  Center(
                    child: Container(
                      width: 80, height: 80,
                      decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(24)),
                      child: const Icon(Icons.verified_user_rounded, size: 40, color: AppColors.primary),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('본인 인증', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.dark)),
                  const SizedBox(height: 8),
                  const Text('이름·생년월일 변경 및 계정 보호를 위해\n본인 인증이 필요해요', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: AppColors.mid, fontWeight: FontWeight.w600, height: 1.7)),
                  const SizedBox(height: 32),
                  _buildVerifyOption(Icons.phone_iphone_rounded, AppColors.green3, AppColors.green, '휴대폰 본인 인증', '통신사 인증 (SKT / KT / LGU+)'),
                  const SizedBox(height: 12),
                  _buildVerifyOption(Icons.credit_card_rounded, AppColors.blue3, AppColors.blue, '신용카드 본인 인증', 'VISA / 마스터 / 국내 카드'),
                  const SizedBox(height: 12),
                  _buildVerifyOption(Icons.account_balance_rounded, AppColors.orangeBg, AppColors.orange, '공공 아이핀 인증', '아이핀 계정으로 인증'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVerifyOption(IconData icon, Color bg, Color color, String title, String subtitle) {
    return GestureDetector(
      onTap: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$title 인증은 곧 지원될 예정이에요 🔜'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.primary,
        duration: const Duration(seconds: 2),
      )),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border, width: 1.5)),
        child: Row(
          children: [
            Container(width: 44, height: 44, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)), child: Icon(icon, color: color, size: 22)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 18, color: AppColors.light),
          ],
        ),
      ),
    );
  }

}

// ── 비밀번호 조건 아이템 ─────────────────────────
class _PwCondItem extends StatelessWidget {
  final String label;
  final bool checked;
  const _PwCondItem(this.label, {this.checked = false});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(
            checked ? Icons.check_circle_rounded : Icons.check_circle_outline_rounded,
            size: 13,
            color: checked ? AppColors.green : AppColors.light,
          ),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontSize: 11, color: checked ? AppColors.green : AppColors.mid, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

// ── 알림 설정 페이지 ─────────────────────────────
