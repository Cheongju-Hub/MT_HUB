import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../core/korean_text.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/app_mode.dart';
import '../widgets/common.dart';

// 손님/사장님 모드(Q298)로 알림도 나눈다 — 겸용 계정이 손님 모드에서 "새 리뷰가 달렸어요(내 서비스)"·"키워드에 맞는 새 요청"을
// 보면 누구 입장인지 헷갈렸다(Q308). 사장님만 받는 종류 / 손님만 받는 종류만 나누고, 채팅·예약 취소처럼 양쪽이 받는 건 둘 다에 보인다
const _hostOnlyKinds = {'QUOTE_ACCEPTED', 'QUOTE_REJECTED', 'HOST_INTEREST_RECEIVED', 'AI_PICK_REQUEST', 'REVIEW_RECEIVED', 'KEYWORD_POST_MATCHED'};
const _guestOnlyKinds = {'QUOTE_RECEIVED'};
bool _belongsToOtherMode(NotifItem n) => isHostMode ? _guestOnlyKinds.contains(n.kind) : _hostOnlyKinds.contains(n.kind);

class NotificationPage extends StatefulWidget {
  final VoidCallback onBack;
  final void Function(int count)? onUnreadChanged; // ✅ 읽음 처리 후 뱃지 업데이트
  final void Function(NotifItem n)? onOpenTarget; // ✅ 알림 탭 → 관련 화면으로 이동 (targetType/targetId)
  const NotificationPage({super.key, required this.onBack, this.onUnreadChanged, this.onOpenTarget});

  @override
  State<NotificationPage> createState() => _NotificationPageState();
}

class _NotificationPageState extends State<NotificationPage> {
  List<bool> _readState = [];
  bool _loadFailed = false;
  String _filterType = '전체'; // ✅ 알림 필터 탭
  static const _filters = ['전체', '제안·견적', '채팅', '리뷰', '공지'];

  @override
  void initState() {
    super.initState();
    _readState = kNotifs.map((n) => n.isRead).toList();
    ApiService.loadNotiPrefs().then((_) { if (mounted) setState(() {}); });
    _fetchNotifications();
    savedHostMode.addListener(_onModeChanged);
  }

  void _onModeChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    savedHostMode.removeListener(_onModeChanged);
    super.dispose();
  }

  /// 지금 모드에서 숨긴 알림 (안 읽은 것 수와 함께)
  ({int count, int unread}) get _otherMode {
    var count = 0, unread = 0;
    for (var i = 0; i < kNotifs.length; i++) {
      final n = kNotifs[i];
      if (mutedNotiTypes.contains(n.type) || !_belongsToOtherMode(n)) continue;
      count++;
      if (i < _readState.length && !_readState[i]) unread++;
    }
    return (count: count, unread: unread);
  }

  Widget _otherModeHint(({int count, int unread}) other) {
    final toGuest = isHostMode;
    final who = toGuest ? '손님' : '사장님';
    return InkWell(
      onTap: () => setHostMode(!toGuest),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(
          children: [
            Icon(toGuest ? Icons.person_outline_rounded : Icons.storefront_rounded, size: 18, color: AppColors.light),
            const SizedBox(width: 10),
            Expanded(
              child: Text(keepWords('$who 알림 ${other.count}개${other.unread > 0 ? '(안 읽음 ${other.unread})' : ''}는 $who 모드에서 보여요'),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: other.unread > 0 ? AppColors.dark : AppColors.mid)),
            ),
            const SizedBox(width: 8),
            Text('$who 모드로 →', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
          ],
        ),
      ),
    );
  }

  Future<void> _fetchNotifications() async {
    if (_loadFailed) setState(() => _loadFailed = false);
    try {
      final fetched = await ApiService.fetchNotifications();
      if (!mounted) return;
      setState(() {
        kNotifs
          ..clear()
          ..addAll(fetched);
        _readState = kNotifs.map((n) => n.isRead).toList();
      });
      notifsRevision.value++; // 홈 종 배지도 서버 기준으로
    } catch (_) {
      // 조회 실패 시 기존 목록 유지 — 목록이 없으면 "알림 없음" 대신 실패를 알린다
      if (mounted) setState(() => _loadFailed = true);
    }
  }

// ✅ kNotifs 동적 추가 시 _readState 길이 동기화
  void _syncReadState() {
    if (_readState.length < kNotifs.length) {
      final diff = kNotifs.length - _readState.length;
      for (int i = 0; i < diff; i++) { // 👈 중괄호 추가
        _readState.insert(0, false);
      }
    }
  }

  @override
  void didUpdateWidget(NotificationPage old) {
    super.didUpdateWidget(old);
    _syncReadState();
  }

void _markAllRead() {
    setState(() {
      for (int i = 0; i < _readState.length; i++) { // 👈 중괄호 추가
        _readState[i] = true;
      }
      widget.onUnreadChanged?.call(0);
    });
    
    // 🔄 미읽음 알림 전체 읽음 처리 — kNotifs도 바꿔 홈 종 배지가 0이 된다
    ApiService.markNotifsRead((_) => true);
  }

  // ✅ 필터 적용
  List<(int, NotifItem)> get _filteredNotifs {
    final indexed = kNotifs.asMap().entries
        .where((e) => !mutedNotiTypes.contains(e.value.type) && !_belongsToOtherMode(e.value))
        .map((e) => (e.key, e.value))
        .toList();
    if (_filterType == '전체') return indexed;
    final typeMap = {'제안·견적': 'quote', '채팅': 'chat', '리뷰': 'review', '공지': 'system'};
    return indexed.where((e) => e.$2.type == typeMap[_filterType]).toList();
  }

  IconData _iconFor(String type) {
    switch (type) {
      case 'quote': return Icons.receipt_long_rounded;
      case 'chat':  return Icons.chat_bubble_rounded;
      case 'review': return Icons.star_rounded;
      default:      return Icons.campaign_rounded;
    }
  }

  Color _colorFor(String type) {
    switch (type) {
      case 'quote':  return AppColors.primary;
      case 'chat':   return AppColors.blue;
      case 'review': return AppColors.yellow;
      default:       return AppColors.green;
    }
  }

  @override
  Widget build(BuildContext context) {
    // ✅ kNotifs 동적 추가 시 길이 동기화 — build 진입 시 1회만 실행
    _syncReadState();
    final other = _otherMode;
    final unreadCount = _readState.where((r) => !r).length - other.unread; // 이 모드 알림만
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            // ── 헤더 ──────────────────────────────
            Container(
              color: AppColors.surface,
              padding: const EdgeInsets.fromLTRB(4, 8, 18, 8),
              child: Row(
                children: [
                  IconButton(
  tooltip: '뒤로',
                    icon: const Icon(Icons.chevron_left, color: AppColors.mid, size: 26),
                    onPressed: widget.onBack,
                  ),
                  const Expanded(
                    child: Text('알림', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
                  ),
                  if (unreadCount > 0)
                    GestureDetector(
                      onTap: _markAllRead,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(10)),
                        child: const Text('전체 읽음', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
                      ),
                    ),
                ],
              ),
            ),
            Container(height: 1, color: AppColors.border),

            // ✅ 필터 탭 — 심플한 탭바 스타일
            Container(
              color: AppColors.surface,
              child: Row(
                children: _filters.map((f) {
                  final isSelected = _filterType == f;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _filterType = f),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: isSelected ? AppColors.primary : Colors.transparent,
                              width: 2.5,
                            ),
                          ),
                        ),
                        // 다섯 칸이 좁은 폰·큰 글씨에서도 한 줄로 보이게 넘치면 줄여서 맞춘다
                        child: FittedBox(fit: BoxFit.scaleDown, child: Text(
                          f,
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                            color: isSelected ? AppColors.primary : AppColors.light,
                          ),
                        )),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            Container(height: 1, color: AppColors.border),

            // ── 안읽음 카운트 배너 — 전체 탭일 때만
            if (unreadCount > 0 && _filterType == '전체')
              Container(
                margin: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.primary3,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.primary.withAlpha(51)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.notifications_active_rounded, size: 16, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Text('읽지 않은 알림이 $unreadCount개 있어요', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
                  ],
                ),
              ),

            // ── 알림 리스트 ────────────────────────
            Expanded(
              child: Builder(builder: (ctx) {
                final filtered = _filteredNotifs;
                if (kNotifs.isEmpty && _loadFailed) {
                  return ErrorView(message: '알림을 불러오지 못했어요', onRetry: _fetchNotifications);
                }
                if (filtered.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.notifications_off_outlined, size: 40, color: AppColors.light),
                        const SizedBox(height: 12),
                        Text('$_filterType 알림이 없어요', style: const TextStyle(fontSize: 13, color: AppColors.mid, fontWeight: FontWeight.w600)),
                        if (other.count > 0 && _filterType == '전체') ...[
                          const SizedBox(height: 12),
                          _otherModeHint(other),
                        ],
                      ],
                    ),
                  );
                }
                return RefreshIndicator(onRefresh: _fetchNotifications, child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  itemCount: filtered.length + (other.count > 0 && _filterType == '전체' ? 1 : 0),
                  itemBuilder: (ctx, i) => i < filtered.length ? _buildNotifTile(filtered[i].$1) : _otherModeHint(other),
                ));
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotifTile(int i) {
    final notif = kNotifs[i];
    // ✅ _syncReadState는 didUpdateWidget/initState에서만 호출 — build() 내 사이드이펙트 제거
    final isRead = i < _readState.length ? _readState[i] : true;
    final color = notif.kind.startsWith('RESERVATION') ? AppColors.green : _colorFor(notif.type);

    return GestureDetector(
      onTap: () {
        setState(() {
          _readState[i] = true;
          final remaining = _readState.where((r) => !r).length;
          widget.onUnreadChanged?.call(remaining);
        });
        ApiService.markNotifsRead((n) => n.id == notif.id); // 🔄 PATCH /notifications/:id/read — 홈 종 배지도 함께 줄어든다
        if (notif.canOpen) widget.onOpenTarget?.call(notif);
      },
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        color: isRead ? AppColors.surface : AppColors.primary.withAlpha(26),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 아이콘
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: color.withAlpha(31),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(notif.kind.startsWith('RESERVATION') ? Icons.event_available_rounded : _iconFor(notif.type), size: 20, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 작은 폰·큰 글씨에서 "키워드에 맞는 새 요청…"처럼 잘리지 않게 두 줄까지
                      Expanded(
                        child: Text(keepWords(notif.title),
                          style: TextStyle(fontSize: 13, fontWeight: isRead ? FontWeight.w700 : FontWeight.w900, color: AppColors.dark),
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      ),
                      const SizedBox(width: 8),
                      Text(notif.time, style: TextStyle(fontSize: 10, color: isRead ? AppColors.light : AppColors.primary, fontWeight: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(notif.body, style: const TextStyle(fontSize: 12, color: AppColors.mid, height: 1.5, fontWeight: FontWeight.w500), maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            // 안읽음 점
            if (!isRead)
              Container(
                width: 8, height: 8,
                margin: const EdgeInsets.only(left: 8, top: 4),
                decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
              ),
            // 눌러서 이동할 곳이 있는 알림
            if (notif.canOpen)
              const Padding(
                padding: EdgeInsets.only(left: 4, top: 12),
                child: Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.light),
              ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════
// 1. 메인 페이지 (MainPage)
// ════════════════════════════════════════════════
