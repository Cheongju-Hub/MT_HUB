import 'package:flutter/material.dart';
import '../core/korean_text.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/reverse_data.dart' show hostPhotoOf;
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../services/app_mode.dart';
import '../services/chat_socket_service.dart';
import '../widgets/common.dart';
import 'chat_room_page.dart';

class ChatPage extends StatefulWidget {
  final void Function(int count)? onUnreadChanged;
  final String? initialHostName;
  final VoidCallback? onOpenReservations; // 견적 수락 후 결제하러 예약 내역으로
  final String? initialPostId; // 같은 호스트의 방이 여럿이면 이 글의 방을 연다
  final VoidCallback? onOpenRequest; // 빈 채팅 화면에서 조건 올리기
  final VoidCallback? onOpenHostRequests; // 빈 채팅 화면(사장님)에서 내 서비스에 맞는 요청 보기
  const ChatPage({super.key, this.onUnreadChanged, this.initialHostName, this.initialPostId, this.onOpenReservations, this.onOpenRequest, this.onOpenHostRequests});

  @override
  State<ChatPage> createState() => ChatPageState();
}

class ChatPageState extends State<ChatPage> with AutomaticKeepAliveClientMixin implements TabBackHandler {
  @override
  bool handleTabBack() {
    if (_openRoom == null) return false;
    setState(() => _openRoom = null);
    return true;
  }

  ChatRoom? _openRoom;
  bool _isLoading = true;
  bool _loadFailed = false;

  final Map<String, int> _unreadCounts = {};
  late final AppLifecycleListener _lifecycle;
  final _socket = ChatSocketService(); // ✅ 채팅 목록 실시간 미리보기 — 개인 큐 구독

  @override
  void initState() {
    super.initState();
    _fetchChatRooms(openHostName: widget.initialHostName, openPostId: widget.initialPostId);
    savedHostMode.addListener(_onModeChanged);
    _socket.subscribe('/user/queue/messages', _onLiveMessage);
    _socket.onReconnected = () => _fetchChatRooms(silent: true); // 끊긴 사이의 새 메시지를 목록에 반영
    _socket.connect();
    _lifecycle = AppLifecycleListener(onResume: () {
      _socket.resume();
      _fetchChatRooms(silent: true);
    });
  }

  // ✅ 채팅방을 안 열어도 목록의 마지막 메시지/시간/안읽음 배지가 실시간으로 갱신됨
  void _onLiveMessage(Map<String, dynamic> body) {
    if (!mounted) return;
    final chatroomId = '${body['chatroomId']}';
    final content = body['content'] as String? ?? '';
    final myId = UserSession.instance.userId;
    final isMe = myId != null && myId == (body['senderId'] as int?);

    final idx = kChatRooms.indexWhere((r) => r.id == chatroomId);
    setState(() {
      if (idx >= 0) {
        kChatRooms[idx] = kChatRooms[idx].copyWith(lastMessage: content, time: '방금');
      }
      if (!isMe && _openRoom?.id != chatroomId) {
        _unreadCounts[chatroomId] = (_unreadCounts[chatroomId] ?? 0) + 1;
      }
    });
    if (!isMe && _openRoom?.id != chatroomId) {
      widget.onUnreadChanged?.call(_unreadCounts.values.fold(0, (s, v) => s + v));
    }
  }

  @override
  void dispose() {
    savedHostMode.removeListener(_onModeChanged);
    _lifecycle.dispose();
    _socket.dispose();
    super.dispose();
  }

  Future<void> _fetchChatRooms({String? openHostName, String? openPostId, bool silent = false}) async {
    if (!mounted) return;
    if (!silent) setState(() { _isLoading = true; _loadFailed = false; });
    try {
      final rooms = await ApiService.fetchChatRooms();
      if (!mounted) return;
      setState(() {
        kChatRooms
          ..clear()
          ..addAll(rooms);
        for (final r in rooms) {
          _unreadCounts.putIfAbsent(r.id, () => 0);
        }
        _isLoading = false;
      });
      widget.onUnreadChanged?.call(_unreadCounts.values.fold(0, (s, v) => s + v));
    } catch (e) {
      if (!silent && mounted) setState(() { _isLoading = false; _loadFailed = true; });
    }
    // ✅ 초기 호스트명이 있으면 해당 채팅방 자동 오픈 (실제 채팅방만 — 없으면 열지 않음)
    if (openHostName != null) {
      final match = kChatRooms.where((r) => r.hostName == openHostName && (openPostId == null || r.postId == openPostId)).firstOrNull;
      if (match != null && mounted) _openChatRoom(match);
    }
  }

  /// 채팅 탭에 들어올 때마다 목록을 조용히 다시 받는다 — 제안이 오면 서버가 방을 새로 만들기 때문에,
  /// 처음 한 번만 받으면 손님이 제안 알림을 보고 들어와도 새 방이 보이지 않았다
  void refreshRooms() {
    if (mounted) _fetchChatRooms(silent: true);
  }

  // ✅ 외부에서 새 채팅방 추가 시 unread 0으로 초기화 (GlobalKey 경유)
  void initUnread(String roomId) {
    if (!_unreadCounts.containsKey(roomId)) {
      setState(() => _unreadCounts[roomId] = 0);
    }
  }

  void _openChatRoom(ChatRoom room) {
    setState(() {
      _unreadCounts[room.id] = 0;
      _openRoom = room;
    });
    // ✅ 읽음 처리 후 네비바 뱃지 업데이트
    final total = _unreadCounts.values.fold(0, (s, v) => s + v);
    widget.onUnreadChanged?.call(total);
  }

  @override
  void didUpdateWidget(ChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // ✅ IndexedStack keepAlive 환경에서 initialHostName 변경 시 채팅방 재조회 후 오픈
    // (견적 수락 직후일 수 있어 백엔드에 새로 생긴 채팅방을 다시 불러온다)
    if (widget.initialHostName != null && widget.initialHostName != oldWidget.initialHostName) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fetchChatRooms(openHostName: widget.initialHostName, openPostId: widget.initialPostId);
      });
    }
  }

  @override
  bool get wantKeepAlive => true; // ✅ 탭 전환 시 상태 유지
  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_openRoom != null) {
      // ✅ ChatRoomPage는 자체 SafeArea(AppBar) 있으므로 감싸지 않음
      return ChatRoomPage(
        room: _openRoom!,
        onBack: () => setState(() => _openRoom = null),
        onOpenReservations: widget.onOpenReservations,
      );
    }
    return _buildRoomList();
  }

  Widget _buildRoomList() {
    if (_isLoading) { return Scaffold(
      backgroundColor: AppColors.bg,
      body: ListView.builder(itemCount: 5, itemBuilder: (_, _) => const _ChatRoomSkeleton()),
    );
    }
    final rooms = _rooms;
    final otherMode = kChatRooms.length - rooms.length;
    final totalUnread = rooms.fold(0, (sum, r) => sum + (_unreadCounts[r.id] ?? 0));
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            // 헤더
            Container(
              color: AppColors.surface,
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Text('채팅', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
                      if (totalUnread > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: AppColors.orange, borderRadius: BorderRadius.circular(20)),
                          child: Text('$totalUnread', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            Container(height: 1, color: AppColors.border),
            // 채팅방 목록
            Expanded(
              child: rooms.isEmpty
                  ? (_loadFailed ? ErrorView(message: '채팅 목록을 불러오지 못했어요', onRetry: _fetchChatRooms) : _buildEmptyChat(otherMode))
                  : RefreshIndicator(onRefresh: _fetchChatRooms, child: ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                      itemCount: rooms.length + (otherMode > 0 ? 1 : 0),
                      separatorBuilder: (_, _) => Container(height: 1, color: AppColors.border, margin: const EdgeInsets.only(left: 80)),
                      itemBuilder: (ctx, i) => i < rooms.length ? _buildRoomTile(rooms[i]) : _otherModeHint(otherMode),
                    )),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quoteChip(ChatRoom room) {
    final (String label, Color fg, Color bg) = switch (room.quoteStatus) {
      'ACCEPTED' => ('수락 ${room.quotePrice}', AppColors.successGreen, AppColors.green3),
      // 마감을 거절보다 먼저 본다 — 자동 거절(백엔드 L-05)된 견적도 손님에게는 "마감"
      _ when quoteClosedForGuest(room) => ('마감 ${room.quotePrice}', AppColors.light, AppColors.bg), // 다른 제안을 수락한 요청 (Q285)
      // 사장님에게는 "선택 안 됨" — L-05 이후에는 손님이 다른 제안을 고른 경우도 REJECTED라 "거절됨"은 사실과 다를 수 있다
      'REJECTED' => (room.isGuest ? '거절함' : '선택 안 됨', AppColors.light, AppColors.bg),
      _ => ('${room.isGuest ? '제안' : '견적'} ${room.quotePrice}', AppColors.primary, AppColors.primary3),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(label, maxLines: 1, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: fg)),
    );
  }

  Widget _buildRoomTile(ChatRoom room) {
    return GestureDetector(
      onTap: () => _openChatRoom(room),
      behavior: HitTestBehavior.opaque,
      child: Container(
        color: (_unreadCounts[room.id] ?? 0) > 0 ? AppColors.primary.withAlpha(26) : AppColors.surface,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: [
            // 아바타
            Stack(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: room.color.withAlpha(31),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  // 손님에게는 사장님 서비스 사진을 — 같은 가게 아이콘만 줄지어 있어 누가 누구인지 한눈에 안 보였다
                  clipBehavior: Clip.antiAlias,
                  child: switch (room.isGuest ? hostPhotoOf(room.hostName, cat: room.hostType) : null) {
                    final url? => AppImage(url),
                    _ => Icon(room.icon, color: room.color, size: 24),
                  },
                ),
                if (room.isOnline)
                  Positioned(
                    right: 2,
                    bottom: 2,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: AppColors.green,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.surface, width: 2),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: Text(room.hostName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: (_unreadCounts[room.id] ?? 0) > 0 ? FontWeight.w900 : FontWeight.w700, color: AppColors.dark))),
                      Text(room.time, style: TextStyle(fontSize: 11, color: (_unreadCounts[room.id] ?? 0) > 0 ? AppColors.primary : AppColors.light, fontWeight: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(6)),
                        child: Text(room.hostType, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppColors.mid)),
                      ),
                      if (room.postTitle != null) ...[
                        const SizedBox(width: 6),
                        Expanded(child: Text(room.postTitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600))),
                      ] else
                        const Spacer(),
                      // 이 방의 제안 금액·상태 — 같은 요청에 사장님이 여럿이면 목록만 보고 어느 방이 얼마였는지, 수락한 방이 어디인지 알 수 있게.
                      // 이름 줄에 두면 큰 글씨에서 사장님 이름이 "대청호스…"로 잘려 요청 제목 줄 끝에 둔다
                      if (room.quotePrice != null) ...[
                        const SizedBox(width: 6),
                        _quoteChip(room),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(room.lastMessage, style: TextStyle(fontSize: 12, color: (_unreadCounts[room.id] ?? 0) > 0 ? AppColors.dark : AppColors.mid, fontWeight: (_unreadCounts[room.id] ?? 0) > 0 ? FontWeight.w700 : FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      if ((_unreadCounts[room.id] ?? 0) > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          width: 20,
                          height: 20,
                          decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                          child: Center(child: Text('${_unreadCounts[room.id] ?? 0}', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900))),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 모드를 바꾸면 그 모드의 방이 아닌 열린 방은 닫고 목록을 다시 그린다
  void _onModeChanged() {
    if (!mounted) return;
    setState(() {
      if (_openRoom != null && _openRoom!.isGuest == isHostMode) _openRoom = null;
    });
  }

  /// 손님/사장님 모드 — 지금 모드의 방만 보인다 (Q304). 겸용 계정이 사장님 모드로 바꿨는데 손님으로 받은 제안 방이 섞여 있었다
  List<ChatRoom> get _rooms {
    final host = isHostMode;
    return kChatRooms.where((r) => r.isGuest != host).toList();
  }

  /// 다른 모드의 대화가 있으면 사라진 게 아니라는 걸 알리고 바로 바꾸게 한다
  Widget _otherModeHint(int count) {
    final toGuest = isHostMode;
    final who = toGuest ? '손님' : '사장님';
    final unread = kChatRooms.where((r) => r.isGuest == toGuest).fold(0, (s, r) => s + (_unreadCounts[r.id] ?? 0));
    return InkWell(
      onTap: () => setHostMode(!toGuest),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(
          children: [
            Icon(toGuest ? Icons.person_outline_rounded : Icons.storefront_rounded, size: 18, color: AppColors.light),
            const SizedBox(width: 10),
            Expanded(
              child: Text(keepWords('$who으로 나눈 대화 $count개${unread > 0 ? '(새 메시지 $unread)' : ''}는 $who 모드에서 보여요'),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: unread > 0 ? AppColors.dark : AppColors.mid)),
            ),
            const SizedBox(width: 8),
            Text('$who 모드로 →', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyChat(int otherMode) {
    // 사장님 모드에서 "조건을 올리면 사장님이 먼저 연락해요"는 맞지 않았다 — 사장님은 견적을 보내면 방이 열린다 (Q287, Q304부터 모드 기준)
    final host = isHostMode && widget.onOpenHostRequests != null;
    final onTap = host ? widget.onOpenHostRequests : widget.onOpenRequest;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72, height: 72,
            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.border, width: 1.5)),
            child: const Icon(Icons.chat_bubble_outline_rounded, size: 32, color: AppColors.light),
          ),
          const SizedBox(height: 16),
          const Text('아직 채팅이 없어요', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.dark)),
          const SizedBox(height: 6),
          Text(host ? '손님 요청에 견적을 보내면 그 손님과 채팅방이 열려요' : '조건을 올리면 사장님이 먼저 연락해요!',
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
          const SizedBox(height: 20),
          // 안내 문구대로 바로 조건 올리기(사장님은 맞는 요청 보기)로 (전에는 눌러도 반응 없는 장식이었다)
          if (onTap != null)
            Material(
              color: AppColors.primary3,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Text(host ? '맞는 손님 요청 보기 →' : '조건 올리고 제안 받기 →', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.primary)),
                ),
              ),
            ),
          if (otherMode > 0) ...[
            const SizedBox(height: 28),
            _otherModeHint(otherMode),
          ],
        ],
      ),
    );
  }
}


// 채팅 목록 스켈레톤
class _ChatRoomSkeleton extends StatelessWidget {
  const _ChatRoomSkeleton();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: Row(
      children: [
        SkeletonBox(width: 52, height: 52, radius: 16),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                SkeletonBox(width: 120, height: 13),
                SkeletonBox(width: 40, height: 11),
              ]),
              const SizedBox(height: 6),
              SkeletonBox(width: double.infinity, height: 11),
            ],
          ),
        ),
      ],
    ),
  );
}

// ── 채팅방 상세 ────────────────────────────────
