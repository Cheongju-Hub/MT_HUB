import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import 'chat_room_page.dart';

class ChatPage extends StatefulWidget {
  final void Function(int count)? onUnreadChanged;
  final String? initialHostName;
  final void Function(Map<String, dynamic> reservation)? onReservationConfirmed; // ✅ 예약 확정 전달
  const ChatPage({super.key, this.onUnreadChanged, this.initialHostName, this.onReservationConfirmed});

  @override
  State<ChatPage> createState() => ChatPageState();
}

class ChatPageState extends State<ChatPage> with AutomaticKeepAliveClientMixin {
  ChatRoom? _openRoom;
// ignore: prefer_final_fields
  bool _isLoading = false; // 🔄 fetchChatRooms() 연동 시 사용

  final Map<String, int> _unreadCounts = {
    '1': 2, '2': 1, '3': 0, '4': 0, '5': 2, '6': 0, '7': 0,
  };

  @override
  void initState() {
    super.initState();
    // ✅ 초기 호스트명이 있으면 해당 채팅방 자동 오픈
    if (widget.initialHostName != null) {
      final match = kChatRooms.where((r) => r.hostName.contains(widget.initialHostName!)).firstOrNull;
      if (match != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _openChatRoom(match));
      }
    }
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
    // ✅ IndexedStack keepAlive 환경에서 initialHostName 변경 시 채팅방 재오픈
    if (widget.initialHostName != null && widget.initialHostName != oldWidget.initialHostName) {
      final match = kChatRooms.where((r) => r.hostName.contains(widget.initialHostName!)).firstOrNull;
      if (match != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openChatRoom(match);
        });
      }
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
        onReservationConfirmed: widget.onReservationConfirmed, // ✅ MyPage 동기화
      );
    }
    return _buildRoomList();
  }

/* // 🔄 추후 백엔드 연동 시 주석 해제
  Future<void> _fetchChatRooms() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      // 🔄 교체: final rooms = await ApiService.fetchChatRooms();
      // setState(() { /* _chatRooms = rooms; */ });
      await Future.delayed(const Duration(milliseconds: 300));
      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }
  */

  Widget _buildRoomList() {
    if (_isLoading) { return Scaffold(
      backgroundColor: AppColors.bg,
      body: ListView.builder(itemCount: 5, itemBuilder: (_, _) => const _ChatRoomSkeleton()),
    );
    }
    final totalUnread = _unreadCounts.values.fold(0, (sum, v) => sum + v);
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
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.edit_outlined, color: AppColors.mid, size: 18),
                  ),
                ],
              ),
            ),
            Container(height: 1, color: AppColors.border),
            // 채팅방 목록
            Expanded(
              child: kChatRooms.isEmpty
                  ? _buildEmptyChat()
                  : ListView.separated(
                      physics: const BouncingScrollPhysics(),
                      itemCount: kChatRooms.length,
                      separatorBuilder: (_, _) => Container(height: 1, color: AppColors.border, margin: const EdgeInsets.only(left: 80)),
                      itemBuilder: (ctx, i) => _buildRoomTile(kChatRooms[i]),
                    ),
            ),
          ],
        ),
      ),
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
                  child: Icon(room.icon, color: room.color, size: 24),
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
                      Text(room.hostName, style: TextStyle(fontSize: 14, fontWeight: (_unreadCounts[room.id] ?? 0) > 0 ? FontWeight.w900 : FontWeight.w700, color: AppColors.dark)),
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

  Widget _buildEmptyChat() {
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
          const Text('견적을 요청하면 호스트가 먼저 연락해요!', style: TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
          const SizedBox(height: 20),
          // ✅ 탐색탭으로 이동해서 서비스 찾기 안내
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(12)),
            child: const Text('탐색 탭에서 서비스를 찾아보세요 →', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
          ),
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
