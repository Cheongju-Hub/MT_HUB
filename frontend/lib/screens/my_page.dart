import 'package:clock/clock.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme.dart';
import '../core/profile_rules.dart';
import '../models/models.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../services/app_mode.dart' show savedHostMode, isHostMode, setHostMode;
import '../models/reverse_data.dart';
import '../widgets/cancel_reservation_dialog.dart';
import '../core/korean_text.dart';
import '../widgets/common.dart';
import '../widgets/info_sheets.dart';
import '../models/payment.dart';
import 'checkout_page.dart';
import 'post_detail_page.dart';
import 'service_detail_page.dart';
import 'login_screen.dart';
import 'alarm_settings_page.dart';
import 'host_services_page.dart';
import 'host_reservations_page.dart';
import 'host_quotes_page.dart';
import 'host_reviews_page.dart';

class _ProfileEditSheet extends StatefulWidget {
  final String initialName;
  final String initialEmail;
  final void Function(String name) onSaved; // 이메일은 로그인 계정이라 바꿀 수 없다 (회원정보 수정과 같은 규칙)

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
  String? _nameError;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _nameCtrl.dispose(); // ✅ 위젯 소멸 시 자동 dispose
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
        // 작은 폰에서 키보드가 올라오면 시트가 넘쳤다(26px) — 입력칸은 스크롤, 저장 버튼은 늘 아래에 보이게.
        // 키보드가 있을 때는 아래 여백(홈 바 자리)을 줄인다
        padding: EdgeInsets.fromLTRB(18, 12, 18, MediaQuery.of(context).viewInsets.bottom > 0 ? 12 : 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(child: SingleChildScrollView(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 20),
            const Text('프로필 수정', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
            const SizedBox(height: 20),
            const Text('이름', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
            const SizedBox(height: 6),
            _inputField(_nameCtrl, action: TextInputAction.done),
            if (_nameError != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text(_nameError!, style: const TextStyle(fontSize: 11, color: AppColors.orange, fontWeight: FontWeight.w700)),
              ),
            const SizedBox(height: 14),
            const Text('이메일', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
            const SizedBox(height: 6),
            // 로그인 계정이라 여기서는 바꿀 수 없다 — 전에는 인증 없이 바뀐 것처럼 보였다 (팀 테스트 11/11)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border, width: 1.5)),
              child: Row(children: [
                Expanded(child: Text(widget.initialEmail, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: AppColors.light))),
                const Icon(Icons.lock_outline_rounded, size: 16, color: AppColors.light),
              ]),
            ),
            const SizedBox(height: 6),
            const Text('이메일은 로그인 계정이라 변경할 수 없어요.', style: TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600)),
              ],
            ))),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  final error = nameError(_nameCtrl.text, before: widget.initialName);
                  if (error != null) {
                    setState(() => _nameError = error);
                    return;
                  }
                  Navigator.pop(context);
                  widget.onSaved(_nameCtrl.text.trim());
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

  Widget _inputField(TextEditingController ctrl, {TextInputType? type, TextInputAction? action}) => Container(
    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border, width: 1.5)),
    child: TextField(
      controller: ctrl,
      keyboardType: type,
      textInputAction: action,
      style: const TextStyle(fontSize: 14, color: AppColors.dark),
      decoration: const InputDecoration(border: InputBorder.none, contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12)),
    ),
  );
}

class MyPage extends StatefulWidget {
  final Map<String, String>? newQuote;
  final VoidCallback? onNavigateToSearch; // ✅ 찜 빈 상태 → 탐색탭
  final void Function(String hostName, {String? postId})? onNavigateToChat; // ✅ 찜 상세 → 채팅 바로 이동
  final String? initialSubPage; // ✅ 외부에서 서브페이지 지정 (예: 'quotes')
  final int? refreshTrigger; // ✅ 값이 바뀔 때마다 예약/견적/리뷰 재조회 (마이 탭 재진입 시)
  /// 다른 탭에서 연 하위 화면(initialSubPage)을 뒤로 닫을 때 — 그 탭으로 돌아갔으면 true
  final bool Function()? onExternalSubBack;
  const MyPage({super.key, this.newQuote, this.onNavigateToSearch, this.onNavigateToChat, this.initialSubPage, this.refreshTrigger, this.onExternalSubBack});

  @override
  State<MyPage> createState() => _MyPageState();
}

class _MyPageState extends State<MyPage> with AutomaticKeepAliveClientMixin implements TabBackHandler {
  @override
  bool handleTabBack() {
    if (_selectedQuotePost != null) {
      setState(() { _selectedQuotePost = null; _subPage = 'quotes'; });
      return true;
    }
    if (_selectedWishItem != null) {
      setState(() { _selectedWishItem = null; _subPage = 'wishlist'; });
      return true;
    }
    if (_subPage == null) return false;
    if (_subPage == 'hostServices') _fetchServiceCount(); // 서비스를 등록·삭제했을 수 있다
    if (_subPage == 'hostReservations') _fetchHostPending(); // 확정·거절했을 수 있다
    _closeSubPage();
    return true;
  }

  // 다른 탭(홈 "결제하기" 등)에서 바로 연 하위 화면 — 뒤로 누르면 마이 첫 화면이 아니라 온 탭으로 돌아간다 (팀 테스트 11/11)
  String? _externalSub;

  void _closeSubPage() {
    final external = _externalSub != null && _externalSub == _subPage;
    _externalSub = null;
    setState(() => _subPage = null);
    if (external) widget.onExternalSubBack?.call();
  }

  String? _subPage;
  PostData? _selectedQuotePost; // ✅ 견적 등록 후 바로 PostDetailPage 렌더링

  bool _reservationsLoading = true;
  bool _reservationsFailed = false;
  bool _quotesFailed = false;
  bool _reviewsFailed = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialSubPage != null) {
      _subPage = widget.initialSubPage;
    }
    payTarget.addListener(_onPayTarget);
    postsRevision.addListener(_onRevision); // 다른 화면에서 제안 수락·취소·결제하면 내 요청·예약도 바로 (전엔 탭을 다시 들어와야 바뀌었다)
    savedHostMode.addListener(_onModeChanged);
    _fetchReservations();
    _fetchReviews();
    _fetchMyPosts();
    _syncProfile();
    _fetchServiceCount();
  }

  /// 등록한 서비스가 있으면 이름 옆 배지를 '사장님'으로. 실패하면 배지를 '손님'으로 둔다
  int _myServiceCount = 0;
  bool _serviceCountLoaded = false; // 불러오기 전에는 0이어도 사장님 메뉴를 줄이지 않는다 (사장님 화면이 깜빡이지 않게)
  Future<void> _fetchServiceCount() async {
    try {
      final n = await ApiService.fetchMyServiceCount();
      if (mounted) setState(() { _myServiceCount = n; _serviceCountLoaded = true; });
      if (n > 0) await _fetchHostPending();
    } catch (_) {}
  }

  /// 사장님이 확정할 예약 수 — 홈 "확정할 예약 N건"과 같은 기준(이용일이 지난 대기 예약은 뺌).
  /// 전에는 "내 서비스 관리" 옆에만 숫자(서비스 개수)가 있고 할 일이 있는 "받은 예약 요청"엔 없었다 (Q352)
  int _hostPending = 0;
  Future<void> _fetchHostPending() async {
    try {
      final list = await ApiService.fetchHostReservations();
      final n = list.where((r) => r['reservationStatus'] == 'PENDING' && !reservationStarted(r['startDate'] as String?)).length;
      if (mounted) setState(() => _hostPending = n);
    } catch (_) {}
  }

  /// 전화번호 등은 로그인 응답에 없어 서버에서 받아 둔다
  Future<void> _syncProfile() async {
    try {
      final me = await ApiService.fetchMe();
      if (!mounted) return;
      setState(() {
        UserSession.instance.name = me['name'] ?? UserSession.instance.name;
        UserSession.instance.phone = me['phone'] ?? '';
      });
    } catch (_) {
      // 실패하면 다음 진입 때 다시 받는다 — 저장할 때도 다시 확인한다
    }
  }

  Future<void> _fetchMyPosts() async {
    try {
      final posts = await ApiService.fetchMyPosts();
      if (!mounted) return;
      setState(() {
        _quotesFailed = false;
        kMyQuotes
          ..clear()
          ..addAll(newestFirst(posts).map((p) => { // 서버는 오래된 글부터 준다
            'postId': p.id,
            'title': p.title,
            'cat': p.cat,
            'date': p.deadline,
            'status': p.isOpen ? '모집중' : closedLabel(p),
            'bids': '${p.bidCount}',
            'budget': p.budget,
          }));
      });
    } catch (_) {
      // 조회 실패 시 로컬에 낙관적으로 추가된 항목만 유지
      if (mounted) setState(() => _quotesFailed = true);
    }
  }

  /// 내 요청 마감 — 서버에 남는 기록이므로 목록에서 지우지 않고 상태만 바꾼다
  Future<void> _closeRequest(String? postId) async {
    if (postId == null) return;
    try {
      await ApiService.closePost(postId);
      final i = kPosts.indexWhere((p) => p.id == postId);
      if (i >= 0) kPosts[i] = kPosts[i].copyWith(status: 'CLOSED');
      postsRevision.value++;
      await _fetchMyPosts();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ApiService.errorMessage(e, fallback: '요청을 마감하지 못했어요')),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: const Duration(seconds: 2),
      ));
    }
  }

  static const _reservationStatusLabel = {
    'PENDING': '대기중', 'CONFIRMED': '확정', 'CANCELLED': '취소됨',
  };

  /// 예약 카드 오른쪽 위 상태 — (글자, 배경, 글자색). 그리는 때의 날짜로 정한다(받아 둔 목록을 며칠 뒤에 봐도 맞게).
  /// 결제까지 끝나고 이용 마지막 날이 된 예약은 "확정"보다 "이용 완료", 결제 없이 이용일이 지난 예약은 "결제 대기"보다 "기간 지남" — 사장님 받은 예약(Q320)과 같은 말
  static (String, Color, Color) _reservationBadge(Map<String, dynamic> r) {
    final status = r['reservationStatus'];
    if (status == 'CONFIRMED' && r['paymentStatus'] == 'PAID' && _lastUseDay(r) != null && _usageEnded(r)) return ('이용 완료', AppColors.bg, AppColors.light); // 날짜를 모르면 "확정" 그대로
    if (r['status'] == '결제 대기' && reservationStarted(r['startDate'] as String?)) return ('기간 지남', AppColors.bg, AppColors.light);
    if (r['status'] == '결제 대기') return ('결제 대기', AppColors.orangeBg, AppColors.orange);
    final label = r['status']?.toString() ?? '대기중';
    return status == 'CONFIRMED' ? (label, AppColors.green3, AppColors.green) : (label, AppColors.primary3, AppColors.primary);
  }

  Future<void> _fetchReservations() async {
    if (!mounted) return;
    // 당겨서 새로고침할 때는 목록을 유지한 채 바꾼다
    setState(() { _reservationsLoading = _reservations.isEmpty; _reservationsFailed = false; });
    try {
      final list = await ApiService.fetchMyReservations();
      if (!mounted) return;
      setState(() {
        _reservations
          ..clear()
          ..addAll(list.map((r) => {
            'reservationId': '${r['reservationId']}',
            'title': r['optionName'] as String,
            'date': reservationPeriod(r['startDate'] as String?, r['endDate'] as String?),
            'startDate': r['startDate'] as String?,
            'endDate': r['endDate'] as String?,
            'people': '${r['headcount']}명',
            'price': '₩${formatWon(r['price'] as int)}',
            'priceRaw': r['price'] as int,
            // 수락으로 확정됐어도 결제 전이면 손님에게는 '결제 대기' — '확정'인데 결제하라고 하면 헷갈린다.
            // 바로 예약하고 결제를 안 한 예약(PENDING)도 같다 — 결제하면 서버가 바로 확정하므로 손님이 기다릴 건 없다.
            // 전에는 "대기중" + 결제하기 버튼이라 무엇을 기다리는지 알 수 없었다 (Q309)
            'status': r['reservationStatus'] != 'CANCELLED' && (r['paymentStatus'] ?? 'PENDING') == 'PENDING' ? '결제 대기' : _reservationStatusLabel[r['reservationStatus'] as String] ?? '대기중',
            'reservationStatus': r['reservationStatus'] as String,
            'paymentStatus': r['paymentStatus'] as String? ?? 'PENDING',
            'refundAmount': r['refundAmount'] as int?,
            'cat': '예약',
            'color': AppColors.primary,
            'hostId': r['hostId'],
            'hostName': r['hostName'],
            'postId': r['postId'],
            'quoteId': r['quoteId'],
          }));
        _reservationsLoading = false;
      });
      _payTargetIfReady();
    } catch (_) {
      if (mounted) setState(() { _reservationsLoading = false; _reservationsFailed = true; });
    }
  }

  // "결제하러 가기"·"결제하기"로 들어오면 목록에서 한 번 더 찾지 않게 그 예약의 결제 화면을 바로 연다.
  // 방금 수락한 예약은 목록에 아직 없을 수 있어 신호가 오면 새로 불러온 뒤 찾는다. 결제 대기가 아니면 목록만 보여 준다
  void _onPayTarget() {
    if (payTarget.value != null) _fetchReservations();
  }

  void _payTargetIfReady() {
    final key = payTarget.value;
    if (key == null || !mounted) return;
    final r = _reservations.where((r) => r['status'] == '결제 대기' && (r['postId']?.toString() == key || r['reservationId']?.toString() == key)).firstOrNull;
    payTarget.value = null;
    if (r != null) _payReservation(r);
  }

  /// 신호가 몰려 와도(홈 새로고침 + 수락 등) 한 번만 다시 받는다
  Timer? _revisionDebounce;
  void _onRevision() {
    _revisionDebounce?.cancel();
    _revisionDebounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted || UserSession.instance.token == null) return;
      _fetchMyPosts();
      _fetchReservations();
      if (_myServiceCount > 0) _fetchHostPending();
    });
  }

  // 회원정보·비밀번호 입력칸 — 전에는 build 안에서 새로 만들어, 채팅·알림이 와서 화면이 다시 그려질 때마다 쓰던 글이 지워졌다
  final _editName = TextEditingController();
  final _editEmail = TextEditingController();
  final _editPhone = TextEditingController();
  final _pwCurrent = TextEditingController();
  final _pwNew = TextEditingController();
  final _pwConfirm = TextEditingController();
  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _changingPw = false;

  /// 회원정보 수정·비밀번호 변경을 열 때만 칸을 채우거나 비운다
  void _openAccountPage(String page) {
    if (page == 'editProfile') {
      _editName.text = _userName;
      _editEmail.text = _userEmail;
      _editPhone.text = UserSession.instance.phone;
    } else {
      for (final c in [_pwCurrent, _pwNew, _pwConfirm]) {
        c.clear();
      }
      _obscureCurrent = _obscureNew = _obscureConfirm = true;
    }
    setState(() => _subPage = page);
  }

  @override
  void dispose() {
    payTarget.removeListener(_onPayTarget);
    postsRevision.removeListener(_onRevision);
    _revisionDebounce?.cancel();
    savedHostMode.removeListener(_onModeChanged);
    for (final c in [_editName, _editEmail, _editPhone, _pwCurrent, _pwNew, _pwConfirm]) {
      c.dispose();
    }
    super.dispose();
  }

  /// 손님/사장님 모드를 바꾸면 열려 있던 하위 화면을 닫는다 (Q304) — 사장님 모드 마이 탭에 손님 예약 내역이 그대로 떠 있었다
  void _onModeChanged() {
    if (!mounted || (_subPage == null && _selectedQuotePost == null && _selectedWishItem == null)) return;
    // 사장님 모드로 바뀔 때 보고 있던 사장님 화면은 그대로 둔다 — 첫 서비스 등록이 사장님 모드로 바꾸는데(Q307),
    // 그때 내 서비스 화면이 닫히면 "가격 옵션 추가하기" 안내가 사라졌다. 회원정보·설정 화면은 모드와 상관없다
    const modeFree = {'editProfile', 'changePw', 'alarmSettings'};
    if (_selectedQuotePost == null && _selectedWishItem == null &&
        (modeFree.contains(_subPage) || (isHostMode && ((_subPage?.startsWith('host') ?? false) || _subPage == 'keywordSettings')))) {
      return;
    }
    setState(() { _subPage = null; _selectedQuotePost = null; _selectedWishItem = null; _externalSub = null; });
  }

  // ── 결제하기 — 결제 화면(CheckoutPage)에서 수단 선택·결제·영수증까지 처리 ──
  bool _openingCheckout = false; // 빠르게 두 번 누르면 결제 화면이 두 개 겹쳐 열렸다

  Future<void> _payReservation(Map<String, dynamic> r) async {
    if (_openingCheckout) return;
    // 이용일이 지난 예약은 결제하면 취소·환불도 못 한다(서버가 시작된 예약 취소를 막음) — 결제 화면으로 보내지 않는다
    if (reservationStarted(r['startDate'] as String?)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('이용일이 지난 예약이라 결제할 수 없어요'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.dark,
        duration: Duration(seconds: 2),
      ));
      return;
    }
    _openingCheckout = true;
    try {
      await openCheckout(context, CheckoutOrder(
      reservationId: r['reservationId'] as String,
      title: r['title'] as String,
      // 누구에게 결제하는지 — 결제 화면 주문 정보·완료 화면("○○님께 예약이 전달됐어요")에 쓰인다. 전에는 넘기지 않아 업체 이름이 빠졌다
      hostName: r['hostName'] as String?,
      schedule: r['date'] as String?,
      headcount: int.tryParse('${r['people']}'.replaceAll(RegExp(r'[^\d]'), '')),
      amount: r['priceRaw'] as int,
    ));
    } finally {
      _openingCheckout = false;
    }
    // 결제 없이 나와도 다시 받는다 — 승인 응답만 끊겨 서버에서는 결제가 끝났을 수 있다
    if (!mounted) return;
    await _fetchReservations();
  }

  int? _headcountOf(Map<String, dynamic> r) => int.tryParse('${r['people']}'.replaceAll(RegExp(r'[^\d]'), ''));

  /// 단톡방에 붙여 넣을 회비 안내(결제 완료 화면과 같은 문구)
  Future<void> _copyDues(Map<String, dynamic> r) async {
    final order = CheckoutOrder(
      reservationId: r['reservationId'] as String,
      title: r['title'] as String,
      hostName: r['hostName'] as String?,
      schedule: r['date'] as String?,
      headcount: _headcountOf(r),
      amount: r['priceRaw'] as int,
    );
    await Clipboard.setData(ClipboardData(text: duesNotice(order, order.amount)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('회비 안내를 복사했어요. 단톡방에 붙여 넣어 보세요'),
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.primary,
      duration: Duration(seconds: 2),
    ));
  }

  Future<void> _cancelReservation(Map<String, dynamic> r) async {
    final done = await showCancelReservationDialog(context, reservationId: r['reservationId'] as String);
    if (!done || !mounted) return;
    await _fetchReservations();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('예약을 취소했어요'),
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.mid,
      duration: Duration(seconds: 2),
    ));
  }

  ServiceItem? _selectedWishItem; // ✅ 찜 목록 → 서비스 상세

  // ✅ 프로필 — UserSession 싱글톤에서 읽기
  String get _userName  => UserSession.instance.name;
  String get _userEmail => UserSession.instance.email;

  /// 전시 시연 계정 — 관람객이 비밀번호·이름을 바꾸면 다음 관람객의 "시연 계정" 버튼 로그인이 막히거나
  /// 시연 장면 이름이 달라진다 → 계정 정보 수정만 막는다 (요청·견적·예약 같은 체험은 그대로)
  bool get _isDemoAccount => _userEmail.startsWith('demo-') && _userEmail.endsWith('@spacehub.test');

  /// 시연 계정이면 안내만 하고 false
  bool _allowAccountEdit() {
    if (!_isDemoAccount) return true;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(keepWords('시연 계정은 이름·비밀번호를 바꿀 수 없어요. 다음 관람객도 같은 계정을 써요')),
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.mid,
      duration: Duration(seconds: 2),
    ));
    return false;
  }

  // ✅ kMyQuotes 전역 참조 — QuotePage 등록 시 실시간 반영
  List<Map<String, String>> get _quotes => kMyQuotes;
  final List<Map<String, dynamic>> _reviews = [];
  final Set<String> _reviewedReservationIds = {};
  // ✅ 리뷰 작성 대기 = 결제까지 끝난 예약 중 이용이 끝났고(마지막 날 포함) 아직 리뷰를 안 쓴 것
  // (전에는 결제만 하면 이용 전에도 리뷰를 쓸 수 있었다 — 팀 테스트 11/11 "예약만 해도 리뷰 쓰기 가능")
  List<Map<String, dynamic>> get _pendingReviews => _reservations
      .where((r) => _isPaidConfirmed(r) && _usageEnded(r) && !_reviewedReservationIds.contains(r['reservationId']))
      .toList();

  static bool _isPaidConfirmed(Map<String, dynamic> r) => r['reservationStatus'] == 'CONFIRMED' && r['paymentStatus'] == 'PAID';

  /// 이용 마지막 날 — 끝나는 날이 없으면 시작일
  static DateTime? _lastUseDay(Map<String, dynamic> r) =>
      DateTime.tryParse((r['endDate'] ?? r['startDate'] ?? '') as String);

  /// 오늘이 이용 마지막 날이거나 그 뒤면 이용이 끝난 것으로 본다. 날짜를 모르면 막지 않는다
  static bool _usageEnded(Map<String, dynamic> r) {
    final last = _lastUseDay(r);
    if (last == null) return true;
    final now = clock.now();
    return !DateTime(last.year, last.month, last.day).isAfter(DateTime(now.year, now.month, now.day));
  }

  // 리뷰 관리에서 먼저 보여 줄 쪽 — '작성한 리뷰'로 들어오면 작성한 리뷰, '리뷰 작성 대기'로 들어오면 대기 (팀 테스트 11/11)
  bool _reviewShowWritten = false;

  Future<void> _fetchReviews() async {
    try {
      final list = await ApiService.fetchMyReviews();
      if (!mounted) return;
      setState(() {
        _reviewsFailed = false;
        _reviews
          ..clear()
          ..addAll(list.map((r) => {
            'service': r['hostName'] as String? ?? '사장님',
            // 무엇을 이용했는지 — 즉시 예약은 서비스 이름, 견적 수락 예약은 서버가 비워 두므로 예약 내역의 제목(요청 제목)으로 찾는다
            'serviceTitle': r['serviceTitle'] as String?,
            'reservationId': r['reservationId'] == null ? null : '${r['reservationId']}',
            'date': (r['createdAt'] as String).substring(0, 10).replaceAll('-', '.'),
            'rating': (r['rating'] as num).toDouble(),
            'comment': (r['content'] as String?)?.isNotEmpty == true ? r['content'] as String : '별점만 남겼어요',
          }));
        _reviewedReservationIds
          ..clear()
          ..addAll(list.where((r) => r['reservationId'] != null).map((r) => '${r['reservationId']}'));
      });
    } catch (_) {
      // 조회 실패 시 기존 목록 유지 — 비어 있으면 "리뷰 없음" 대신 실패를 알린다
      if (mounted) setState(() => _reviewsFailed = true);
    }
  }
  final List<Map<String, dynamic>> _reservations = [
  ];

  /// 리뷰 카드의 둘째 줄 — 어떤 이용에 대한 리뷰인지 (업체 이름만으로는 어느 예약인지 모른다)
  String? _reviewedWhat(Map<String, dynamic> review) {
    final title = review['serviceTitle'] as String?;
    if (title != null && title.isNotEmpty) return title;
    final id = review['reservationId'];
    if (id == null) return null;
    for (final r in _reservations) {
      if (r['reservationId'] == id) return r['title'] as String?;
    }
    return null;
  }

  void _showProfileEdit(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _ProfileEditSheet(
        initialName: _userName,
        initialEmail: _userEmail,
        onSaved: (name) async {
          final before = UserSession.instance.name;
          setState(() => UserSession.instance.name = name);
          String? failure;
          try {
            await ApiService.updateProfile(name: name, phone: UserSession.instance.phone);
          } catch (e) {
            failure = ApiService.errorMessage(e, fallback: '프로필 저장에 실패했어요');
          }
          final ok = failure == null;
          if (!ok && mounted) setState(() => UserSession.instance.name = before); // 저장 못 했으면 화면도 되돌린다
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(failure ?? '프로필이 수정됐어요! ✅'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: ok ? AppColors.green : AppColors.orange,
            duration: const Duration(seconds: 2),
          ));
        },
      ),
    );
  }

  @override
  bool get wantKeepAlive => true; // ✅ 탭 전환 시 상태 유지

    // Future<void> _fetchMyData() async {

  @override
  void didUpdateWidget(MyPage old) {
    super.didUpdateWidget(old);
    // ✅ 마이 탭 재진입 시마다 예약 내역을 최신 상태로 재조회
    // (즉시예약 등은 newReservation 콜백이 연결돼있지 않아 캐시된 목록이 낡을 수 있음)
    if (widget.refreshTrigger != null && widget.refreshTrigger != old.refreshTrigger) {
      _fetchReservations();
      _fetchMyPosts();
      _fetchReviews();
      _syncProfile();
    }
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
        _externalSub = _subPage;
      });
    }
    if (widget.newQuote != null && widget.newQuote != old.newQuote) {
      // ✅ kMyQuotes는 _pushQuotePage에서 이미 insert됨 → 여기선 setState만
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_externalSub != null && _subPage != _externalSub) _externalSub = null; // 다른 화면으로 옮겼으면 되돌아갈 탭도 잊는다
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
    if (_subPage == 'editProfile') return _buildEditProfilePage(context);
    if (_subPage == 'changePw') return _buildChangePwPage(context);
    if (_subPage == 'alarmSettings') return _buildAlarmSettingsPage(context);
    if (_subPage == 'keywordSettings') return AlarmSettingsPage(onBack: _closeSubPage, focusKeywords: true);
    if (_subPage == 'hostServices') return HostServicesPage(onBack: () { _fetchServiceCount(); _closeSubPage(); });
    if (_subPage == 'hostReservations') return HostReservationsPage(onBack: () { _fetchHostPending(); _closeSubPage(); }, onNavigateToChat: widget.onNavigateToChat);
    if (_subPage == 'hostQuotes') return HostQuotesPage(onBack: _closeSubPage, onNavigateToChat: widget.onNavigateToChat);
    if (_subPage == 'hostReviews') return HostReviewsPage(onBack: _closeSubPage);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: ListView(
        physics: const BouncingScrollPhysics(),
        children: [
          // ── 상단 프로필 헤더 ──────────────────────────
          Container(
            color: AppColors.surface,
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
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
                                                            _buildSettingsTile(ctx, Icons.language_outlined, '언어 설정', '한국어', onTap: _showLanguage),
                              _buildSettingsTile(ctx, Icons.notifications_outlined, '알림 설정', '', onTap: () => setState(() => _subPage = 'alarmSettings')),
                              _buildSettingsTile(ctx, Icons.lock_outline_rounded, '개인정보 처리방침', '', onTap: () => _showTextSheet('개인정보 처리방침', kPrivacyText)),
                              _buildSettingsTile(ctx, Icons.info_outline_rounded, '앱 버전', 'v1.0.0', onTap: () => _toast('SPACE HUB v1.0.0 · 최신 버전이에요')),
                            ],
                          ),
                        ),
                      ),
                      behavior: HitTestBehavior.opaque,
                      // 보이는 버튼은 36, 누르는 영역은 48×48. 오른쪽 끝은 전과 같게 맞춤.
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12)),
                            child: const Icon(Icons.settings_outlined, color: AppColors.mid, size: 18, semanticLabel: '설정'),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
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
                                child: Text(isHostMode ? '사장님' : '손님', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: AppColors.primary)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(_userEmail, style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          GestureDetector(
                            onTap: () { if (_allowAccountEdit()) _showProfileEdit(context); }, // ✅ 실제 수정 다이얼로그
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
                // 활동 통계 요약 — 손님 활동이라 사장님 모드에선 뺀다 (사장님 현황은 홈에) (Q304)
                if (!isHostMode) ValueListenableBuilder<Set<String>>(
                  valueListenable: wishedServiceIds,
                  builder: (_, wished, _) {
                    final items = [
                      ('내 요청',  '${_quotes.length}건',  'quotes',        false),
                      ('찜 목록',  '${wished.length + kPosts.where((p) => wishedPostIds.value.contains(p.id)).length}개',   'wishlist',      false),
                      ('확정 예약', '${_reservations.where((r) => r['reservationStatus'] == 'CONFIRMED').length}건', 'reservations', false),
                      ('작성 리뷰', '${_reviews.length}개', 'reviews',      false),
                    ];
                    return Container(
                      decoration: BoxDecoration(
                        color: AppColors.bg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border, width: 1.5),
                      ),
                      child: Row(
                        children: [
                          for (int i = 0; i < items.length; i++) ...[
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() { if (items[i].$3 == 'reviews') _reviewShowWritten = true; _subPage = items[i].$3; }),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 16),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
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
                    );
                  },
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // 사장님 모드: 사장님 메뉴가 맨 위, 손님 활동(보관함·리뷰)은 손님 모드로 보내는 한 줄 (Q304)
          if (isHostMode) ...[
            _hostMenuCard(),
            const SizedBox(height: 10),
            _buildSectionCard(
              title: '손님 활동',
              icon: Icons.person_outline_rounded,
              iconColor: AppColors.mid,
              children: [
                _buildMenuItem(icon: Icons.swap_horiz_rounded, iconBg: AppColors.primary3, iconColor: AppColors.primary, label: '내 요청·예약 내역·리뷰는 손님 모드에서', onTap: () => setHostMode(false)),
              ],
            ),
            const SizedBox(height: 10),
          ] else ...[
          // ── 보관함 ──────────────────────────────────
          ValueListenableBuilder<Set<String>>(
            valueListenable: wishedServiceIds,
            builder: (_, wished, _) => _buildSectionCard(
            title: '보관함',
            icon: Icons.bookmark_border_rounded,
            iconColor: AppColors.primary,
            children: [
              _buildMenuItem(icon: Icons.receipt_long_rounded, iconBg: AppColors.primary3, iconColor: AppColors.primary, label: '내 요청', badge: '${_quotes.length}', onTap: () => setState(() => _subPage = 'quotes')),
              _buildMenuItem(icon: Icons.history_rounded, iconBg: AppColors.orangeBg, iconColor: AppColors.orange, label: '예약 내역', onTap: () => setState(() => _subPage = 'reservations')),
              _buildMenuItem(icon: Icons.favorite_border_rounded, iconBg: AppColors.pink.withAlpha(31), iconColor: AppColors.pink, label: '찜 목록', badge: '${wished.length}', onTap: () => setState(() => _subPage = 'wishlist')),
            ],
          ),
          ),

          const SizedBox(height: 10),

          // ── 호스트 관리 ───────────────────────────
          _hostMenuCard(),

          const SizedBox(height: 10),

          // ── 리뷰 관리 ─────────────────────────────
          _buildSectionCard(
            title: '리뷰 관리',
            icon: Icons.star_border_rounded,
            iconColor:  AppColors.yellow,
            children: [
              _buildMenuItem(icon: Icons.rate_review_outlined, iconBg: AppColors.yellowBg, iconColor: AppColors.yellow, label: '작성한 리뷰', badge: '${_reviews.length}', onTap: () => setState(() { _reviewShowWritten = true; _subPage = 'reviews'; })),
              _buildMenuItem(icon: Icons.pending_actions_outlined, iconBg: AppColors.green3, iconColor: AppColors.green, label: '리뷰 작성 대기', badge: '${_pendingReviews.length}', badgeColor: AppColors.orange, onTap: () => setState(() { _reviewShowWritten = false; _subPage = 'reviews'; })),
            ],
          ),

          const SizedBox(height: 10),
          ],

          // ── 회원정보 ───────────────────────────────
          _buildSectionCard(
            title: '회원정보',
            icon: Icons.manage_accounts_outlined,
            iconColor: AppColors.mid,
            children: [
              _buildMenuItem(icon: Icons.person_outline_rounded, iconBg: AppColors.bg, iconColor: AppColors.mid, label: '회원정보 수정', onTap: () { if (_allowAccountEdit()) _openAccountPage('editProfile'); }),
              _buildMenuItem(icon: Icons.lock_outline_rounded, iconBg: AppColors.bg, iconColor: AppColors.mid, label: '비밀번호 변경', onTap: () { if (_allowAccountEdit()) _openAccountPage('changePw'); }),
              _buildMenuItem(icon: Icons.notifications_outlined, iconBg: AppColors.bg, iconColor: AppColors.mid, label: '알림 설정', onTap: () => setState(() => _subPage = 'alarmSettings')),
            ],
          ),

          const SizedBox(height: 10),

          // ── 고객지원 ───────────────────────────────
          _buildSectionCard(
            title: '고객지원',
            icon: Icons.support_agent_outlined,
            iconColor: AppColors.mid,
            children: [
              _buildMenuItem(icon: Icons.help_outline_rounded, iconBg: AppColors.bg, iconColor: AppColors.mid, label: '자주 묻는 질문', onTap: _showFaq),
              _buildMenuItem(icon: Icons.info_outline_rounded, iconBg: AppColors.bg, iconColor: AppColors.mid, label: '서비스 이용약관', onTap: () => _showTextSheet('서비스 이용약관', kTermsText)),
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
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await ApiService.logout(); // ✅ 서버에서 토큰 폐기 + 세션 + 찜 전역 초기화 (서버 호출이 실패해도 로컬 로그아웃은 끝낸다)
                    if (!context.mounted) return;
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

          const SizedBox(height: 30),
        ],
      ),
    );
  }



  /// 사장님 메뉴 — 손님 모드에서는 보관함 아래, 사장님 모드에서는 맨 위 (Q304)
  Widget _hostMenuCard() {
    return _buildSectionCard(
      title: '사장님 메뉴',
      icon: Icons.storefront_outlined,
      iconColor: AppColors.primary,
      // 서비스가 없는 손님에게 빈 사장님 화면 4개를 보여주지 않고, 사장님이 되는 입구 하나만 둔다
      children: _serviceCountLoaded && _myServiceCount == 0
          ? [
              _buildMenuItem(icon: Icons.add_business_outlined, iconBg: AppColors.primary3, iconColor: AppColors.primary, label: '서비스 등록하고 사장님 시작하기', onTap: () => setState(() => _subPage = 'hostServices')),
            ]
          : [
        _buildMenuItem(icon: Icons.store_mall_directory_outlined, iconBg: AppColors.primary3, iconColor: AppColors.primary, label: '내 서비스 관리', badge: _myServiceCount > 0 ? '$_myServiceCount' : null, onTap: () => setState(() => _subPage = 'hostServices')),
        _buildMenuItem(icon: Icons.event_available_outlined, iconBg: AppColors.green3, iconColor: AppColors.green, label: '받은 예약 요청', badge: _hostPending > 0 ? '확정 대기 $_hostPending' : null, badgeColor: AppColors.orange, onTap: () => setState(() => _subPage = 'hostReservations')),
        _buildMenuItem(icon: Icons.send_outlined, iconBg: AppColors.orangeBg, iconColor: AppColors.orange, label: '내가 보낸 견적', onTap: () => setState(() => _subPage = 'hostQuotes')),
        _buildMenuItem(icon: Icons.star_outline_rounded, iconBg: AppColors.yellowBg, iconColor: AppColors.yellow, label: '받은 리뷰', onTap: () => setState(() => _subPage = 'hostReviews')),
        // 서버는 새 요청을 키워드를 등록한 사장님에게만 알린다 — 알림 설정 깊은 곳에만 있어 사장님이 모르고 지나가기 쉬웠다
        _buildMenuItem(icon: Icons.notifications_active_outlined, iconBg: AppColors.primary3, iconColor: AppColors.primary, label: '새 요청 알림 키워드', onTap: () => setState(() => _subPage = 'keywordSettings')),
      ],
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

  // ── 고객지원 · 설정 시트 (내용과 시트는 widgets/info_sheets.dart — 홈 바닥글도 같은 것을 연다) ─────────────

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating, backgroundColor: AppColors.primary, duration: const Duration(seconds: 2)),
    );
  }

  void _showSheet({required String title, required Widget child, bool keyboard = false}) =>
      showInfoSheet(context, title: title, child: child, keyboard: keyboard);

  void _showTextSheet(String title, String body) => showTextSheet(context, title, body);

  void _showFaq() => showFaqSheet(context);

  void _showLanguage() {
    _showSheet(
      title: '언어 설정',
      child: Column(
        children: const [
          ListTile(contentPadding: EdgeInsets.zero, title: Text('한국어', style: TextStyle(fontWeight: FontWeight.w700)), trailing: Icon(Icons.check_rounded, color: AppColors.primary)),
          ListTile(contentPadding: EdgeInsets.zero, enabled: false, title: Text('English'), subtitle: Text('지원 예정')),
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
            if (badge != null && badge != '0') // 0은 숨긴다 (빨간 "리뷰 작성 대기 0"이 할 일처럼 보였다)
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
  Widget _buildSettingsTile(BuildContext ctx, IconData icon, String label, String value, {VoidCallback? onTap}) {
    return GestureDetector(
      onTap: () {
        Navigator.pop(ctx);
        if (onTap != null) {
          onTap();
        } else {
          _toast('$label 기능은 곧 추가될 예정이에요');
        }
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
  tooltip: '뒤로',
            icon: const Icon(Icons.chevron_left, color: AppColors.mid, size: 26),
            onPressed: _closeSubPage,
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
            _buildSubPageHeader(context, '내 요청'),
            Container(height: 1, color: AppColors.border),
            Expanded(
              child: quotes.isEmpty
                ? (_quotesFailed
                    ? ErrorView(message: '내 요청을 불러오지 못했어요', onRetry: _fetchMyPosts)
                    : const Center(child: Text('아직 올린 요청이 없어요', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark))))
                : RefreshIndicator(onRefresh: _fetchMyPosts, child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                padding: const EdgeInsets.all(18),
                itemCount: quotes.length,
                itemBuilder: (ctx, i) {
                  final q = quotes[i];
                  final isDone = q['status']?.toString() != '모집중';
                  final canDelete = !isDone;
                  return Dismissible(
                    key: ValueKey(q['postId'] ?? 'quote_$i'),
                    direction: canDelete ? DismissDirection.endToStart : DismissDirection.none,
                    background: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(color: AppColors.orange.withAlpha(38), borderRadius: BorderRadius.circular(16)),
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.lock_outline_rounded, color: AppColors.orange, size: 24), // 마감은 삭제가 아니라 글이 남는다 (휴지통이면 지워지는 줄 안다)
                          SizedBox(height: 4),
                          Text('마감', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.orange)),
                        ],
                      ),
                    ),
                    confirmDismiss: (_) async {
                      final yes = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        title: const Text('요청 마감', style: TextStyle(fontWeight: FontWeight.w900)),
                        // 받은 제안이 있으면 마감 뒤엔 그 제안도 수락할 수 없다는 것까지 알린다
                        content: Text(
                          '이 요청을 마감할까요?\n마감하면 더 이상 제안을 받을 수 없어요.'
                          '${(int.tryParse(q['bids'] ?? '') ?? 0) > 0 ? '\n받은 제안 ${q['bids']}개도 수락할 수 없게 돼요.' : ''}',
                          style: const TextStyle(fontSize: 13, color: AppColors.mid),
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('아니요', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700))),
                          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('마감하기', style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w800))),
                        ],
                      ),
                      );
                      if (yes == true) await _closeRequest(q['postId']);
                      return false; // 카드는 남기고 상태만 '마감'으로 바뀐다
                    },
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
                            // 작은 폰·큰 글씨에서 버튼과 겹쳐 넘치지 않게 칩 둘은 자리가 모자라면 다음 줄로
                            Expanded(
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(8)),
                                    child: Text('예산 ${q['budget']}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.mid)),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(8)),
                                    child: Text('제안 ${q['bids']}개', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.primary)),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            // ✅ 모집중 → PostDetailPage(bids) 직접 진입
                            if (q['postId'] != null)
                              GestureDetector(
                                onTap: () {
                                  final post = kPosts.where((p) => p.id == q['postId']).firstOrNull;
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
                                      Text(q['bids'] == '0' ? '요청 보기' : '제안 ${q['bids']}개 확인', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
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
              )),
            ),
          ],
        ),
      ),
    );
  }

  // ── 찜 목록 ────────────────────────────────────
  /// 찜한 요청글 — 눌러서 다시 볼 수 있어야 찜한 의미가 있다
  Widget _buildWishedPost(PostData p) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).push(SlideRoute(page: PostDetailPage(
        post: p,
        onBack: () => Navigator.pop(context),
        onNavigateToQuote: () {
          Navigator.pop(context);
          widget.onNavigateToSearch?.call();
        },
        onNavigateToChat: widget.onNavigateToChat,
      ))),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border, width: 1.5)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(8)),
                  child: const Text('요청', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.primary)),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text('${p.cat} · ${p.loc}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600))),
                if (!p.isOpen) const Text('마감', style: TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 8),
            Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark)),
            const SizedBox(height: 6),
            Text('${p.count} · 예산 ${p.budget}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _buildWishlistPage(BuildContext context) {
    // ✅ ValueNotifier 기반 실제 찜 목록
    return ListenableBuilder(
      listenable: Listenable.merge([wishedServiceIds, wishedPostIds]),
      builder: (_, _) {
        final wishes = kServices.where((s) => wishedServiceIds.value.contains(s.id)).toList();
        final posts = kPosts.where((p) => wishedPostIds.value.contains(p.id)).toList();
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            _buildSubPageHeader(context, '찜 목록'),
            Container(height: 1, color: AppColors.border),
            Expanded(
              child: wishes.isEmpty && posts.isEmpty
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
                          const Text('찜한 서비스와 요청이 없어요', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark)),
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
                      itemCount: posts.length + wishes.length,
                      itemBuilder: (ctx, index) {
                        if (index < posts.length) return _buildWishedPost(posts[index]);
                        final i = index - posts.length;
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
                                  image: s.imageUrl != null
                                    ? DecorationImage(image: appImageProvider(s.imageUrl!), fit: BoxFit.cover)
                                    : null,
                                ),
                                child: s.imageUrl == null ? Center(child: Icon(s.icon, color: s.tagColor, size: 30)) : null,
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
                                          // 리뷰 없는 서비스는 "★ 0.0"(나쁜 평점처럼 보임) 대신 "신규"
                                          if ((int.tryParse(s.reviewCount) ?? 0) == 0)
                                            const Text('신규', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.primary))
                                          else
                                            Row(children: [const Icon(Icons.star_rounded, size: 12, color: AppColors.yellow), const SizedBox(width: 2), Text(s.score, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.dark))]),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              // ✅ 찜 해제 버튼
                              GestureDetector(
                                onTap: () async {
                                  if (!await ApiService.toggleWish(s.id) && context.mounted) showWishFailed(context);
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
              child: _reviewsFailed && reviews.isEmpty
                ? ErrorView(message: '리뷰를 불러오지 못했어요', onRetry: _fetchReviews)
                : RefreshIndicator(onRefresh: _fetchReviews, child: ListView(
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                padding: const EdgeInsets.all(18),
                children: [
                  // ── 작성 대기 / 작성한 리뷰 — 들어온 메뉴에 맞는 쪽을 먼저 보여 주고 눌러서 바꾼다 ──
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border, width: 1.5)),
                    child: Row(children: [
                      for (final (written, label, count) in [(false, '작성 대기', pending.length), (true, '작성한 리뷰', reviews.length)])
                        Expanded(
                          child: Semantics(
                            button: true,
                            selected: _reviewShowWritten == written,
                            child: GestureDetector(
                              onTap: () => setState(() => _reviewShowWritten = written),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _reviewShowWritten == written ? AppColors.primary : Colors.transparent,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text('$label $count',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: _reviewShowWritten == written ? Colors.white : AppColors.mid,
                                    )),
                              ),
                            ),
                          ),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  // ── 리뷰 작성 대기 ──
                  if (!_reviewShowWritten && pending.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      alignment: Alignment.center,
                      child: Text(
                        keepWords(_reservations.any((r) => _isPaidConfirmed(r) && !_usageEnded(r))
                            ? '리뷰는 이용이 끝난 뒤에 쓸 수 있어요.\n이용 마지막 날부터 여기에 나타나요'
                            : '지금 쓸 수 있는 리뷰가 없어요'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.mid, height: 1.6),
                      ),
                    ),
                  if (!_reviewShowWritten && pending.isNotEmpty) ...[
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
                                Text(p['title'] as String, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark), maxLines: 1, overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 3),
                                // 어느 사장님 예약인지 — 리뷰 대상
                                // 사장님 이름과 날짜를 나눠 — 큰 글씨에서 한 덩어리면 끝 날짜가 "20…"로 잘렸다
                                if (p['hostName'] != null)
                                  Text(p['hostName'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600)),
                                Text(p['date'] as String, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            onPressed: () => _showReviewSheet(
                              context,
                              serviceName: p['title'] as String,
                              hostName: p['hostName'] as String?,
                              reservationId: p['reservationId'] as String,
                            ),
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
                  ],

                  // ── 작성한 리뷰 ──
                  if (!_reviewShowWritten)
                    const SizedBox.shrink()
                  else if (reviews.isEmpty)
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
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(r['service'] as String, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark), maxLines: 1, overflow: TextOverflow.ellipsis),
                                      if (_reviewedWhat(r) case final what?)
                                        Text(what, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ],
                                  ),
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
              )),
            ),
          ],
        ),
      ),
    );
  }

  // ── 리뷰 작성 바텀시트 ────────────────────────
  void _showReviewSheet(BuildContext context, {required String serviceName, String? hostName, required String reservationId}) {
    int rating = 0;
    bool isSubmitting = false;
    String? reviewError; // 시트 안에 보여 준다 — 스낵바는 시트 뒤에 가려졌다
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
            // 키보드가 올라오면 아래 여백(홈 인디케이터 자리)을 줄여 입력칸이 한 줄이라도 더 보이게
            padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.of(ctx).viewInsets.bottom > 0 ? 12 : 36),
            // 작은 폰에서 키보드가 올라오면 시트가 화면보다 길어져 등록 버튼이 가려졌다 — 내용만 스크롤하고
            // 등록 버튼은 스크롤 밖 아래에 고정 (스크롤 안에 두면 키보드 위로 버튼 윗부분만 보였다)
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              Flexible(child: SingleChildScrollView(child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 20),
                // 누구에 대한 리뷰인지가 먼저 — 전에는 요청 제목("20명 펜션 찾아요")만 있어 어느 사장님을 평가하는지 몰랐다
                Text(hostName ?? serviceName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text(
                  keepWords(hostName == null ? '이용하신 서비스는 어떠셨나요?' : '$serviceName · 이용은 어떠셨나요?'),
                  maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600),
                ),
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
                if (reviewError != null) ...[
                  const SizedBox(height: 10),
                  Text(reviewError!, style: const TextStyle(fontSize: 12, color: AppColors.orange, fontWeight: FontWeight.w700)),
                ],
              ],
              ))),
                const SizedBox(height: 16),
                AnimatedOpacity(
                  opacity: rating > 0 ? 1.0 : 0.45,
                  duration: const Duration(milliseconds: 200),
                  child: ElevatedButton(
                    onPressed: (rating > 0 && !isSubmitting)
                        ? () async {
                            setModalState(() => isSubmitting = true);
                            try {
                              await ApiService.createReview(
                                reservationId: reservationId,
                                rating: rating,
                                content: reviewCtrl.text.trim(),
                              );
                            } catch (e) {
                              // 첫 등록이 시간 초과로 실패한 것처럼 보였어도 서버엔 저장됐을 수 있다 — 다시 누르면 "이미 리뷰를 작성했습니다"(409)라
                              // 전에는 계속 "실패"만 보이고 창이 닫히지 않았다 → 이미 쓴 리뷰면 등록된 것으로 보고 닫는다
                              final already = e is ApiException && e.message.contains('이미 리뷰');
                              if (!already) {
                                if (ctx.mounted) setModalState(() { isSubmitting = false; reviewError = ApiService.errorMessage(e, fallback: '리뷰 등록에 실패했어요. 잠시 후 다시 시도해주세요'); });
                                return;
                              }
                            }
                            postsRevision.value++; // 홈 "리뷰 쓰기" 카드도 바로 빠진다
                            if (ctx.mounted) Navigator.pop(ctx);
                            await _fetchReviews();
                            // 리뷰 관리에서 썼으면 방금 쓴 리뷰가 보이게 '작성한 리뷰' 쪽으로 넘긴다
                            if (mounted) setState(() => _reviewShowWritten = true);
                            if (!context.mounted) return;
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
                    child: isSubmitting
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                        : const Text('리뷰 등록하기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
              child: _reservationsLoading
                  ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                  : _reservationsFailed && reservations.isEmpty
                  ? ErrorView(message: '예약 내역을 불러오지 못했어요', onRetry: _fetchReservations)
                  : reservations.isEmpty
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
                          const Text('첫 단체 모임을 계획해보세요!', style: TextStyle(fontSize: 12, color: AppColors.mid)),
                          // 제안을 수락하거나 서비스를 바로 예약하면 여기에 생긴다 — 둘 다 탐색 탭에서 시작
                          if (widget.onNavigateToSearch != null) ...[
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
                              child: const Text('서비스 둘러보기 →', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
                            ),
                          ],
                        ],
                      ),
                    )
                  : RefreshIndicator(onRefresh: _fetchReservations, child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                      padding: const EdgeInsets.all(18),
                      itemCount: reservations.length,
                      itemBuilder: (ctx, i) {
                        final r = reservations[i];
                        // 요청에서 나온 예약은 그 요청의 카테고리 아이콘, 즉시 예약은 달력 아이콘
                        // (이모지는 웹에서 글꼴을 따로 받아야 해 오프라인 시연장에서 빈칸이 될 수 있다)
                        final post = r['postId'] == null ? null : kPosts.where((p) => p.id == '${r['postId']}').firstOrNull;
                        final meta = post == null ? null : catMeta(post.cat);
                        final color = meta?.color ?? AppColors.primary;
                        final icon = meta?.icon ?? Icons.event_available_rounded;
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
                                child: Icon(icon, color: color, size: 24),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(r['title'] as String, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    if (r['hostName'] != null && !(r['title'] as String).contains(r['hostName'] as String)) ...[
                                      const SizedBox(height: 2),
                                      Text(r['hostName'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
                                    ],
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        const Icon(Icons.calendar_today_outlined, size: 11, color: AppColors.light),
                                        const SizedBox(width: 4),
                                        // 기간("11.22 — 11.23")이 큰 글씨·긴 상태 배지("결제 대기") 옆에서 넘치지 않게
                                        Flexible(child: Text(r['date'] as String, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600))),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Text(r['people'] as String, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                                        const SizedBox(width: 8),
                                        Text(r['price'] as String, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.primary)),
                                        if (r['paymentStatus'] != 'PENDING') ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(color: r['paymentStatus'] == 'PAID' ? AppColors.green3 : AppColors.orangeBg, borderRadius: BorderRadius.circular(6)),
                                            child: Text(paymentStatusLabel(r['paymentStatus'] as String?), style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: r['paymentStatus'] == 'PAID' ? AppColors.green : AppColors.orange)),
                                          ),
                                        ],
                                      ],
                                    ),
                                    if (r['refundAmount'] != null) ...[
                                      const SizedBox(height: 4),
                                      Text('환불 ₩${formatWon(r['refundAmount'] as int)}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.orange)),
                                    ],
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _reservationBadge(r).$2,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  _reservationBadge(r).$1,
                                  style: TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.w800,
                                    color: _reservationBadge(r).$3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                              if (r['paymentStatus'] == 'PENDING' && r['reservationStatus'] != 'CANCELLED' && reservationStarted(r['startDate'] as String?)) ...[
                                const SizedBox(height: 10),
                                const Text('이용일이 지나 결제할 수 없는 예약이에요', style: TextStyle(fontSize: 12, color: AppColors.light, fontWeight: FontWeight.w700)),
                              ] else if (r['paymentStatus'] == 'PENDING' && r['reservationStatus'] != 'CANCELLED') ...[
                                const SizedBox(height: 10),
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton(
                                    onPressed: () => _payReservation(r),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.primary,
                                      minimumSize: const Size.fromHeight(40),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      elevation: 0,
                                    ),
                                    child: const Text('결제하기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
                                  ),
                                ),
                              ],
                              // 결제까지 끝났지만 아직 이용 전 — 리뷰 버튼이 왜 없는지, 언제 생기는지 알려 준다 (전시 투어 11/14)
                              if (_isPaidConfirmed(r) && !_usageEnded(r) && _lastUseDay(r) != null) ...[
                                const SizedBox(height: 10),
                                Text(
                                  '${_lastUseDay(r)!.month}월 ${_lastUseDay(r)!.day}일 이용이 끝나면 여기서 리뷰를 쓸 수 있어요',
                                  style: const TextStyle(fontSize: 12, color: AppColors.light, fontWeight: FontWeight.w700),
                                ),
                              ],
                              // 결제해서 확정된 예약도 취소할 수 있다 (가능 여부는 환불 미리보기가 알려준다)
                              if (r['reservationStatus'] != 'CANCELLED') ...[
                                const SizedBox(height: 10),
                                Wrap(
                                  alignment: WrapAlignment.end, // 버튼이 셋이어도 좁은 폰·큰 글씨에서 넘치지 않게
                                  children: [
                                    // 결제까지 끝난 예약은 여기서 바로 리뷰를 쓴다 (전에는 마이 > 리뷰 관리에서만)
                                    if (_pendingReviews.any((p) => p['reservationId'] == r['reservationId']))
                                      TextButton(
                                        onPressed: () => _showReviewSheet(context, serviceName: r['title'] as String, hostName: r['hostName'] as String?, reservationId: r['reservationId'] as String),
                                        child: const Text('리뷰 쓰기', style: TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w800)),
                                      )
                                    // 리뷰를 쓰고 나면 버튼이 그냥 사라지지 않고 썼다는 표시를 남긴다
                                    else if (_reviewedReservationIds.contains(r['reservationId']))
                                      const Padding(
                                        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.check_circle_rounded, size: 14, color: AppColors.green),
                                            SizedBox(width: 4),
                                            Text('리뷰 작성함', style: TextStyle(fontSize: 12, color: AppColors.green, fontWeight: FontWeight.w800)),
                                          ],
                                        ),
                                      ),
                                    // 결제 완료 창을 닫은 뒤에도 단톡방용 회비 안내를 다시 복사할 수 있게
                                    if (r['paymentStatus'] == 'PAID' && perPersonDues(r['priceRaw'] as int, _headcountOf(r)) != null)
                                      TextButton(
                                        onPressed: () => _copyDues(r),
                                        child: const Text('회비 안내', style: TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w800)),
                                      ),
                                    // 제안으로 만든 예약은 채팅방이 있다 — 일정 조율로 바로 돌아간다
                                    if (r['quoteId'] != null && r['hostName'] != null && widget.onNavigateToChat != null)
                                      TextButton(
                                        onPressed: () {
                                          setState(() => _subPage = null);
                                          widget.onNavigateToChat!(r['hostName'] as String, postId: r['postId'] == null ? null : '${r['postId']}');
                                        },
                                        child: const Text('사장님과 채팅', style: TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w800)),
                                      ),
                                    // 이용이 시작된 예약은 서버가 취소를 막는다 — 눌러도 오류만 나므로 숨긴다 (에뮬레이터 전시 점검 11/15)
                                    if (!reservationStarted(r['startDate'] as String?))
                                      TextButton(
                                        onPressed: () => _cancelReservation(r),
                                        child: const Text('예약 취소', style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w700, fontSize: 12)),
                                      ),
                                  ],
                                ),
                              ],
                            ], // Column children end
                          ), // Column end
                        );
                      },
                    )),
            ),
          ],
        ),
      ),
    );
  }

  // ── 회원정보 수정 ───────────────────────────────
  Widget _buildEditProfilePage(BuildContext context) {
    final nameCtrl = _editName;
    final emailCtrl = _editEmail;
    final phoneCtrl = _editPhone;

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
                excludeFromSemantics: true, // 키보드 닫기용 — 화면 읽기에서 이름 없는 큰 버튼으로 잡히지 않게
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
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    _buildEditField('이름', nameCtrl, Icons.person_outline_rounded, TextInputType.name, action: TextInputAction.next),
                    _buildEditField('이메일', emailCtrl, Icons.email_outlined, TextInputType.emailAddress, readOnly: true),
                    _buildEditField('전화번호', phoneCtrl, Icons.phone_outlined, TextInputType.phone, action: TextInputAction.done,
                        hint: '010-1234-5678', formatters: [PhoneInputFormatter()]),

                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: AppColors.blue3, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.blue2, width: 1.5)),
                      child: const Row(
                        children: [
                          Icon(Icons.info_outline_rounded, size: 14, color: AppColors.blue),
                          SizedBox(width: 8),
                          Expanded(child: Text('이메일은 로그인 계정이라 변경할 수 없어요.', style: TextStyle(fontSize: 11, color: AppColors.blueDeep, fontWeight: FontWeight.w600, height: 1.5))),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    ElevatedButton(
                      onPressed: () async {
                        // 이름·전화번호 규칙 — 틀리면 저장하지 않고 무엇이 틀렸는지 알린다
                        final problem = nameError(nameCtrl.text, before: UserSession.instance.name) ?? phoneError(phoneCtrl.text);
                        if (problem != null) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(problem),
                            behavior: SnackBarBehavior.floating,
                            backgroundColor: AppColors.orange,
                            duration: const Duration(seconds: 2),
                          ));
                          return;
                        }
                        final newName = nameCtrl.text.trim();
                        final newPhone = formatPhone(phoneCtrl.text);
                        try {
                          await ApiService.updateProfile(name: newName, phone: newPhone);
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(ApiService.errorMessage(e, fallback: '회원정보 저장에 실패했어요')),
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: AppColors.orange,
                              duration: const Duration(seconds: 2),
                            ));
                          }
                          return;
                        }
                        if (!context.mounted) return;
                        setState(() {
                          UserSession.instance.name  = newName;
                          UserSession.instance.phone = newPhone;
                          _subPage = null;
                        });
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text('회원정보가 수정됐어요! ✅'),
                          behavior: SnackBarBehavior.floating,
                          backgroundColor: AppColors.green,
                          duration: Duration(seconds: 2),
                        ));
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

  Widget _buildEditField(String label, TextEditingController ctrl, IconData icon, TextInputType type,
      {bool readOnly = false, TextInputAction? action, String? hint, List<TextInputFormatter>? formatters}) {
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
            canRequestFocus: !readOnly, // 읽기 전용 이메일은 키보드 "다음" 이동에서 건너뛴다
            textInputAction: action,
            inputFormatters: formatters,
            style: TextStyle(fontSize: 13, color: readOnly ? AppColors.light : AppColors.dark, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(fontSize: 13, color: AppColors.light),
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
    final currentCtrl = _pwCurrent;
    final newCtrl = _pwNew;
    final confirmCtrl = _pwConfirm;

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
                  excludeFromSemantics: true, // 키보드 닫기용 — 화면 읽기에서 이름 없는 큰 버튼으로 잡히지 않게
                  behavior: HitTestBehavior.translucent,
                  child: ListView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.all(18),
                    children: [
                      const SizedBox(height: 8),
                      _buildPwField('현재 비밀번호', currentCtrl, _obscureCurrent,
                        onToggle: () => setPageState(() => _obscureCurrent = !_obscureCurrent),
                        onChanged: () => setPageState(() {})),
                      const SizedBox(height: 4),
                      _buildPwField('새 비밀번호', newCtrl, _obscureNew,
                        onToggle: () => setPageState(() => _obscureNew = !_obscureNew),
                        onChanged: () => setPageState(() {})),
                      const SizedBox(height: 4),
                      _buildPwField('새 비밀번호 확인', confirmCtrl, _obscureConfirm,
                        onToggle: () => setPageState(() => _obscureConfirm = !_obscureConfirm),
                        onChanged: () => setPageState(() {}), last: true),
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
                    ],
                  ),
                ),
              ),
              // 변경하기는 목록 밖 아래에 — 목록 안에 있으면 키보드가 올라온 동안 버튼이 키보드에 가려 스크롤해야 보였다
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                child: AnimatedOpacity(
                opacity: currentCtrl.text.isNotEmpty && newCtrl.text.length >= 8 && newCtrl.text == confirmCtrl.text ? 1.0 : 0.45,
                duration: const Duration(milliseconds: 200),
                child: ElevatedButton(
                onPressed: !_changingPw && currentCtrl.text.isNotEmpty && newCtrl.text.length >= 8 && newCtrl.text == confirmCtrl.text
                    ? () async {
                        // 두 번 누르면 두 번째가 바뀌기 전 비밀번호로 가서, 성공 안내 뒤에 "비밀번호 불일치"가 떴다
                        setPageState(() => _changingPw = true);
                        try {
                          await ApiService.changePassword(
                            currentPassword: currentCtrl.text,
                            newPassword: newCtrl.text,
                          );
                        } catch (e) {
                          if (mounted) setState(() => _changingPw = false);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(ApiService.errorMessage(e, fallback: '비밀번호를 변경하지 못했어요')),
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: AppColors.orange,
                              duration: const Duration(seconds: 2),
                            ));
                          }
                          return;
                        }
                        if (mounted) setState(() => _changingPw = false);
                        if (!context.mounted) return;
                        setState(() => _subPage = null);
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text('비밀번호가 변경됐어요! 🔐'),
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
                child: _changingPw
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                    : const Text('변경하기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
              ), // ElevatedButton
              ), // AnimatedOpacity
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPwField(String label, TextEditingController ctrl, bool obscure, {required VoidCallback onToggle, required VoidCallback onChanged, bool last = false}) {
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
            textInputAction: last ? TextInputAction.done : TextInputAction.next,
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
    return AlarmSettingsPage(onBack: _closeSubPage);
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
