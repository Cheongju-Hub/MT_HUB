import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/app_mode.dart';

class AlarmSettingsPage extends StatefulWidget {
  final VoidCallback onBack;
  /// 사장님 메뉴 "새 요청 알림 키워드"로 들어오면 키워드 칸까지 내려 둔다 (작은 화면에서는 아래에 가려졌다)
  final bool focusKeywords;
  const AlarmSettingsPage({super.key, required this.onBack, this.focusKeywords = false});
  @override
  State<AlarmSettingsPage> createState() => AlarmSettingsPageState();
}

class AlarmSettingsPageState extends State<AlarmSettingsPage> {
  // ✅ 알림 토글 상태 — 백엔드는 전체 on/off 하나만 지원, 세부 카테고리는 로컬 설정
  bool _notiAll = true;
  bool _notiQuote = true;
  bool _notiChat = true;
  bool _notiReview = true;
  bool _notiMarketing = false;
  bool _notiSystem = true;
  bool _isSaving = false;

  // ✅ 키워드 알림 — 저장하기 버튼과 별개로 추가/삭제 즉시 서버에 반영
  final _kwCtrl = TextEditingController();
  List<KeywordAlertItem> _keywords = [];
  bool _kwLoading = true;
  bool _kwFailed = false; // 못 불러옴 — "등록된 키워드가 없어요"와 구분한다
  bool _kwAdding = false;

  @override
  void initState() {
    super.initState();
    _loadSetting();
    _loadKeywords();
    if (widget.focusKeywords) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _keywordKey.currentContext;
        if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 250), alignment: 0.1);
      });
    }
  }

  final _keywordKey = GlobalKey();

  /// 사장님 모드이거나 사장님 메뉴 "새 요청 알림 키워드"로 들어왔을 때만 사장님 알림 항목을 보인다
  bool get _host => isHostMode || widget.focusKeywords;

  @override
  void dispose() {
    _kwCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadKeywords() async {
    try {
      final list = await ApiService.fetchKeywordAlerts();
      if (mounted) setState(() { _keywords = list; _kwLoading = false; _kwFailed = false; });
    } catch (_) {
      if (mounted) setState(() { _kwLoading = false; _kwFailed = true; });
    }
  }

  Future<void> _addKeyword() async {
    final text = _kwCtrl.text.trim();
    if (text.isEmpty || _kwAdding) return;
    // 같은 키워드를 또 넣으면 칩이 두 개가 되고 알림 칸만 하나 줄어든다 (최대 10개)
    if (_keywords.any((k) => k.keyword.toLowerCase() == text.toLowerCase())) {
      _kwCtrl.clear();
      _showError('이미 등록한 키워드예요');
      return;
    }
    setState(() => _kwAdding = true);
    try {
      final item = await ApiService.addKeywordAlert(text);
      if (!mounted) return;
      setState(() { _keywords.insert(0, item); _kwCtrl.clear(); _kwAdding = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() => _kwAdding = false);
      _showError(ApiService.errorMessage(e, fallback: '키워드를 추가하지 못했어요'));
    }
  }

  Future<void> _deleteKeyword(KeywordAlertItem k) async {
    final index = _keywords.indexOf(k);
    setState(() => _keywords.remove(k));
    try {
      await ApiService.deleteKeywordAlert(k.id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _keywords.insert(index.clamp(0, _keywords.length), k)); // 실패 시 원래 자리로 되돌림
      _showError(ApiService.errorMessage(e, fallback: '키워드 삭제에 실패했어요'));
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.orange,
      duration: const Duration(seconds: 2),
    ));
  }

  Future<void> _loadSetting() async {
    // 세부 설정은 기기에 저장된 값을 사용
    final saved = await ApiService.loadNotiPrefs();
    if (!mounted) return;
    setState(() {
      _notiQuote = saved['quote']!;
      _notiChat = saved['chat']!;
      _notiReview = saved['review']!;
      _notiMarketing = saved['marketing']!;
      _notiSystem = saved['system']!;
    });
    _syncAll();
    try {
      final enabled = await ApiService.fetchNotificationsEnabled();
      // 서버에서 전체 꺼짐이면 그대로 반영 (켜짐이면 로컬 세부 설정 유지)
      if (mounted && !enabled) _toggleAll(false);
    } catch (_) {
      // 조회 실패 시 로컬 값 유지
    }
  }

  // 전체 알림은 서비스 알림(활동·시스템) 기준이다. 마케팅은 따로 동의받는 항목이라 전체 켜기로 켜지 않는다.
  // (전에는 마케팅까지 모두 켜져야 전체가 켜짐이라, 기본값 그대로 저장해도 서버 알림이 통째로 꺼졌다)
  void _toggleAll(bool val) => setState(() {
    _notiAll = val;
    _notiQuote = val; _notiChat = val;
    _notiReview = val; _notiSystem = val;
    if (!val) _notiMarketing = false;
  });

  void _syncAll() {
    final anyOn = _notiQuote || _notiChat || _notiReview || _notiSystem;
    if (anyOn != _notiAll) setState(() => _notiAll = anyOn);
  }

  /// 서버의 on/off는 모든 알림을 막는 스위치라, 켜 둔 알림이 하나라도 있으면 켜 둔다
  bool get _serverEnabled => _notiQuote || _notiChat || _notiReview || _notiSystem || _notiMarketing;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: AppColors.surface,
              padding: const EdgeInsets.fromLTRB(4, 8, 18, 8),
              child: Row(
                children: [
                  IconButton(
  tooltip: '뒤로',icon: const Icon(Icons.chevron_left, color: AppColors.mid, size: 26), onPressed: widget.onBack),
                  const Text('알림 설정', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
                ],
              ),
            ),
            Container(height: 1, color: AppColors.border),
            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.all(18),
                children: [
                  // 전체 알림
                  _buildAlarmSection('전체 알림', [
                    _buildAlarmTile('전체 알림 켜기', '마케팅을 뺀 모든 알림을 한 번에 설정해요', _notiAll, (v) => _toggleAll(v)),
                  ]),
                  const SizedBox(height: 12),
                  // 활동 알림 — 손님 모드엔 사장님만 받는 알림(내 서비스 리뷰·키워드 요청)을 보이지 않는다 (알림 화면 Q308과 같은 기준, 켜 둔 값은 그대로)
                  _buildAlarmSection('활동 알림', [
                    _buildAlarmTile(_host ? '견적·예약 알림' : '제안·예약 알림',
                        _host ? '견적 수락·거절, 받은 예약·취소, AI 픽·키워드 요청 알림' : '새 제안 도착, 예약 확정·취소 알림',
                        _notiQuote, (v) { setState(() => _notiQuote = v); _syncAll(); }),
                    _buildAlarmTile('채팅 알림', '새 메시지 도착 알림', _notiChat, (v) { setState(() => _notiChat = v); _syncAll(); }),
                    if (_host) _buildAlarmTile('리뷰 알림', '내 서비스에 새 리뷰가 달리면 알림', _notiReview, (v) { setState(() => _notiReview = v); _syncAll(); }),
                  ]),
                  const SizedBox(height: 12),
                  if (_host) ...[
                    KeyedSubtree(key: _keywordKey, child: _buildKeywordSection()),
                    const SizedBox(height: 12),
                  ],
                  // 기타 알림
                  _buildAlarmSection('기타 알림', [
                    _buildAlarmTile('마케팅 알림', '이벤트 및 혜택 소식', _notiMarketing, (v) { setState(() => _notiMarketing = v); _syncAll(); }),
                    _buildAlarmTile('시스템 알림', '공지 및 서비스 업데이트', _notiSystem, (v) { setState(() => _notiSystem = v); _syncAll(); }),
                  ]),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: _isSaving ? null : () async {
                      // 저장 뒤 화면이 닫혀도 안내를 띄울 수 있게 미리 잡아 둔다
                      final messenger = ScaffoldMessenger.of(context);
                      setState(() => _isSaving = true);
                      try {
                        await ApiService.saveNotiPrefs({
                          'quote': _notiQuote, 'chat': _notiChat, 'review': _notiReview,
                          'marketing': _notiMarketing, 'system': _notiSystem,
                        });
                        await ApiService.updateNotificationsEnabled(_serverEnabled);
                      } catch (e) {
                        if (!mounted) return;
                        setState(() => _isSaving = false);
                        messenger.showSnackBar(SnackBar(
                          content: Text(ApiService.errorMessage(e, fallback: '알림 설정 저장에 실패했어요')),
                          behavior: SnackBarBehavior.floating,
                          backgroundColor: AppColors.orange,
                          duration: const Duration(seconds: 2),
                        ));
                        return;
                      }
                      if (!mounted) return;
                      widget.onBack();
                      messenger.showSnackBar(const SnackBar(
                        content: Text('알림 설정이 저장됐어요! 🔔'),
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
                    child: _isSaving
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                        : const Text('저장하기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKeywordSection() {
    return _buildAlarmSection('키워드 알림', [
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Text('키워드가 들어간 새 요청글이 올라오면 알려드려요 · 최대 10개', style: TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600)),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _kwCtrl,
                maxLength: 30,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _addKeyword(),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                decoration: InputDecoration(
                  hintText: '예) 워크숍, 바비큐, 청주',
                  hintStyle: const TextStyle(fontSize: 12, color: AppColors.light),
                  counterText: '',
                  isDense: true,
                  filled: true,
                  fillColor: AppColors.bg,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.primary)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: _kwAdding || _keywords.length >= 10 ? null : _addKeyword,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: _kwAdding
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('추가', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        child: _kwLoading
            ? const Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
            : _kwFailed && _keywords.isEmpty
                ? Row(children: [
                    const Expanded(child: Text('키워드를 불러오지 못했어요', style: TextStyle(fontSize: 11, color: AppColors.orange, fontWeight: FontWeight.w700))),
                    TextButton(
                      onPressed: () {
                        setState(() { _kwLoading = true; _kwFailed = false; });
                        _loadKeywords();
                      },
                      child: const Text('다시 시도', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                    ),
                  ])
            : _keywords.isEmpty
                ? const Text('등록된 키워드가 없어요', style: TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600))
                : Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _keywords.map((k) => Container(
                      padding: const EdgeInsets.fromLTRB(10, 5, 4, 5),
                      decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(10)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(k.keyword, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
                          GestureDetector(
                            onTap: () => _deleteKeyword(k),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 4),
                              child: Icon(Icons.close_rounded, size: 14, color: AppColors.primary),
                            ),
                          ),
                        ],
                      ),
                    )).toList(),
                  ),
      ),
    ]);
  }

  Widget _buildAlarmSection(String title, List<Widget> items) {
    return Container(
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border, width: 1.5)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.mid, letterSpacing: 0.2)),
          ),
          ...items,
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  Widget _buildAlarmTile(String title, String subtitle, bool value, ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark)),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            thumbColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected) ? AppColors.primary : AppColors.light),
            trackColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected) ? AppColors.primary3 : AppColors.border),
          ),
        ],
      ),
    );
  }
}

// 채팅방 더미 데이터
