import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../services/chat_socket_service.dart';

class ChatRoomPage extends StatefulWidget {
  final ChatRoom room;
  final VoidCallback onBack;
  final void Function(Map<String, dynamic> reservation)? onReservationConfirmed; // ✅ 예약 확정 → MyPage 동기화
  const ChatRoomPage({super.key, required this.room, required this.onBack, this.onReservationConfirmed});

  @override
  State<ChatRoomPage> createState() => _ChatRoomPageState();
}

class _ChatRoomPageState extends State<ChatRoomPage> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _socket = ChatSocketService(); // ✅ 실시간 수신 — 연결 실패해도 REST 폴백으로 계속 동작
  List<Map<String, dynamic>> _messages = [];
  bool _hasText = false; // ✅ 전송 버튼 활성/비활성 상태
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchMessages();
    _socket.connectAndSubscribe(widget.room.id, _onLiveMessage);
    _controller.addListener(() {
      final hasText = _controller.text.trim().isNotEmpty;
      if (hasText != _hasText) setState(() => _hasText = hasText);
    });
  }

  String _nowTimeStr() {
    final now = DateTime.now();
    final hh = now.hour > 12 ? now.hour - 12 : (now.hour == 0 ? 12 : now.hour);
    final mm = now.minute.toString().padLeft(2, '0');
    final ampm = now.hour >= 12 ? '오후' : '오전';
    return '$ampm $hh:$mm';
  }

  // ✅ WebSocket으로 도착한 상대방 메시지 — 내가 보낸 메시지의 에코는 이미 낙관적으로
  // 추가돼 있으므로 무시
  void _onLiveMessage(Map<String, dynamic> body) {
    if (!mounted) return;
    final myId = UserSession.instance.userId;
    final isMe = myId != null && myId == (body['senderId'] as int?);
    if (isMe) return;
    setState(() {
      _messages.add({'isMe': false, 'text': body['content'] as String, 'time': _nowTimeStr()});
    });
    final roomIdx = kChatRooms.indexWhere((r) => r.id == widget.room.id);
    if (roomIdx >= 0) {
      kChatRooms[roomIdx] = kChatRooms[roomIdx].copyWith(lastMessage: body['content'] as String, time: '방금');
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  Future<void> _fetchMessages() async {
    try {
      final fetched = await ApiService.fetchMessages(widget.room.id);
      if (!mounted) return;
      setState(() {
        _messages = fetched;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  void _sendMessage() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _messages.add({'isMe': true, 'text': text, 'time': _nowTimeStr()});
      _controller.clear();
    });
    // ✅ kChatRooms lastMessage/time 갱신 — 채팅 목록에 즉시 반영
    final roomIdx = kChatRooms.indexWhere((r) => r.id == widget.room.id);
    if (roomIdx >= 0) {
      kChatRooms[roomIdx] = kChatRooms[roomIdx].copyWith(
        lastMessage: text,
        time: '방금',
      );
    }
    // ✅ 실시간 소켓이 연결돼 있으면 그쪽으로, 아니면 기존 REST로 폴백
    final sentViaSocket = _socket.sendMessage(widget.room.id, text);
    if (!sentViaSocket) {
      ApiService.sendMessage(widget.room.id, text).catchError((e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('메시지 전송에 실패했어요: $e'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.orange,
          duration: const Duration(seconds: 2),
        ));
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  @override
  void dispose() {
    _socket.dispose();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) { if (!didPop) widget.onBack(); },
      child: Scaffold(
      backgroundColor: AppColors.bg,
      resizeToAvoidBottomInset: true,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(58),
        child: Container(
          decoration: const BoxDecoration(color: AppColors.surface, border: Border(bottom: BorderSide(color: AppColors.border))),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left, color: AppColors.mid, size: 26),
                    onPressed: widget.onBack,
                  ),
                  Container(
                    width: 38, height: 38,
                    decoration: BoxDecoration(color: widget.room.color.withAlpha(31), borderRadius: BorderRadius.circular(12)),
                    child: Icon(widget.room.icon, color: widget.room.color, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(widget.room.hostName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark)),
                        Row(
                          children: [
                            if (widget.room.isOnline)
                              Container(width: 6, height: 6, margin: const EdgeInsets.only(right: 4), decoration: const BoxDecoration(color: AppColors.green, shape: BoxShape.circle)),
                            Text(widget.room.isOnline ? '온라인' : '오프라인', style: TextStyle(fontSize: 10, color: widget.room.isOnline ? AppColors.green : AppColors.light, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.more_vert, color: AppColors.mid, size: 20), onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      backgroundColor: Colors.transparent,
                      builder: (ctx) => Container(
                        decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2))),
                            const SizedBox(height: 16),
                            _buildSheetItem(ctx, Icons.notifications_off_outlined, AppColors.mid, '알림 끄기'),
                            _buildSheetItem(ctx, Icons.block_outlined, AppColors.orange, '차단하기'),
                            _buildSheetItem(ctx, Icons.delete_outline_rounded, AppColors.pink, '채팅방 나가기'),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          // 견적 알림 배너 — 견적 데이터 있는 방만 표시
          if (widget.room.quotePrice != null)
          GestureDetector(
            onTap: () => _showQuoteDetail(),
            child: Container(
            margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.primary3,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.primary.withAlpha(51)),
            ),
            child: Row(
              children: [
                const Icon(Icons.receipt_long_rounded, size: 16, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(child: Text(
                  widget.room.quoteStatus == 'ACCEPTED' ? '견적을 수락했어요 ✓' : '견적서가 도착했어요! 확인해보세요',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary),
                )),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(8)),
                  child: const Text('확인', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
          ),
          // 메시지 목록
          Expanded(
            child: _isLoading
              ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
              : ListView.builder(
              controller: _scrollController,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              itemCount: _messages.length,
              itemBuilder: (ctx, i) {
                // ✅ 첫 메시지에 날짜 구분선 표시
                // 🔄 실제: msg['date'] 필드 비교로 날짜 변경 시 노출
                return Column(
                  children: [
                    if (i == 0) _buildDateDivider('오늘'),
                    _buildBubble(_messages[i]),
                  ],
                );
              },
            ),
          ),
          // 입력창
          Container(
            color: AppColors.surface,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // ✅ 첨부 버튼
                GestureDetector(
                  onTap: () => showModalBottomSheet(
                    context: context,
                    backgroundColor: Colors.transparent,
                    builder: (ctx) => Container(
                      decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2))),
                          const SizedBox(height: 20),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _buildAttachItem(ctx, Icons.photo_library_rounded, AppColors.primary3, AppColors.primary, '앨범'),
                              _buildAttachItem(ctx, Icons.camera_alt_rounded, AppColors.green3, AppColors.green, '카메라'),
                              _buildAttachItem(ctx, Icons.insert_drive_file_rounded, AppColors.blue3, AppColors.blue, '파일'),
                              _buildAttachItem(ctx, Icons.location_on_rounded, AppColors.orangeBg, AppColors.orange, '위치'),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  child: Container(
                    width: 40, height: 40,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border, width: 1.5)),
                    child: const Icon(Icons.add_rounded, color: AppColors.mid, size: 20),
                  ),
                ),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(24), border: Border.all(color: AppColors.border, width: 1.5)),
                    child: TextField(
                      controller: _controller,
                      onSubmitted: (_) => _sendMessage(),
                      textInputAction: TextInputAction.send,
                      onTap: () => WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom()),
                      maxLines: 4,
                      minLines: 1,
                      style: const TextStyle(fontSize: 13, color: AppColors.dark),
                      decoration: const InputDecoration(
                        hintText: '메시지를 입력하세요',
                        hintStyle: TextStyle(fontSize: 13, color: AppColors.light),
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _hasText ? _sendMessage : null,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 44, height: 44,
                    decoration: BoxDecoration(
                      color: _hasText ? AppColors.primary : AppColors.border,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.send_rounded, color: _hasText ? Colors.white : AppColors.light, size: 20),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      ), // Scaffold
    ); // PopScope
  }

  void _showQuoteDetail() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 20),
            Row(
              children: [
                Container(width: 40, height: 40, decoration: BoxDecoration(color: widget.room.color.withAlpha(31), borderRadius: BorderRadius.circular(12)), child: Icon(widget.room.icon, color: widget.room.color, size: 20)),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.room.hostName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.dark)),
                    Text(widget.room.hostType, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text('견적서', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
            const SizedBox(height: 14),
            _buildQuoteRow('서비스', widget.room.hostType),
            _buildQuoteRow('견적 금액', widget.room.quotePrice ?? '-'),
            _buildQuoteRow('인원', widget.room.quotePeople ?? '-'),
            _buildQuoteRow('기간', widget.room.quotePeriod ?? '-'),
            _buildQuoteRow('유효기간', widget.room.quoteDeadline != null ? '${widget.room.quoteDeadline}까지' : '-'),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.green3, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.green.withAlpha(76))),
              child: const Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 14, color: AppColors.green),
                  SizedBox(width: 8),
                  Expanded(child: Text('견적 수락 시 예약이 확정됩니다. 취소 정책을 확인해주세요.', style: TextStyle(fontSize: 11, color: AppColors.green, fontWeight: FontWeight.w600, height: 1.5))),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (!widget.room.isGuest)
              // ✅ 호스트 시점 — 수락/거절은 게스트(게시글 작성자)만 가능, 상태만 표시
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14)),
                child: Text(
                  switch (widget.room.quoteStatus) {
                    'ACCEPTED' => '게스트가 견적을 수락했어요 ✓',
                    'REJECTED' => '게스트가 견적을 거절했어요',
                    _ => '게스트의 응답을 기다리는 중이에요',
                  },
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.mid),
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: widget.room.quoteStatus == 'PENDING'
                          ? () {
                              Navigator.pop(ctx);
                              _rejectQuote();
                            }
                          : () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50), side: const BorderSide(color: AppColors.border, width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                      child: Text(
                        widget.room.quoteStatus == 'PENDING' ? '거절' : '닫기',
                        style: const TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: widget.room.quoteStatus == 'PENDING'
                          ? () {
                              Navigator.pop(ctx);
                              _acceptQuote();
                            }
                          : null,
                      style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                      child: Text(
                        widget.room.quoteStatus == 'ACCEPTED' ? '이미 수락됨' : '견적 수락 ✓',
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuoteRow(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.border))),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, color: AppColors.mid, fontWeight: FontWeight.w600)),
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark)),
        ],
      ),
    );
  }

  Future<void> _acceptQuote() async {
    if (widget.room.quoteId == null) return;
    try {
      await ApiService.acceptQuote(widget.room.quoteId!);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('견적 수락에 실패했어요: $e'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: const Duration(seconds: 3),
      ));
      return;
    }
    if (mounted) _showReservationConfirm();
  }

  Future<void> _rejectQuote() async {
    if (widget.room.quoteId == null) return;
    try {
      await ApiService.rejectQuote(widget.room.quoteId!);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('견적 거절에 실패했어요: $e'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: const Duration(seconds: 3),
      ));
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('견적을 거절했어요'),
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.mid,
      duration: Duration(seconds: 2),
    ));
  }

  void _showReservationConfirm() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 64, height: 64, decoration: BoxDecoration(color: AppColors.green3, borderRadius: BorderRadius.circular(20)), child: const Icon(Icons.check_circle_rounded, color: AppColors.green, size: 36)),
            const SizedBox(height: 16),
            const Text('예약이 확정됐어요! 🎉', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.dark)),
            const SizedBox(height: 8),
            const Text('호스트에게 확정 알림이 전송됐어요.\n즐거운 MT 되세요 🏕️', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: AppColors.mid, height: 1.6)),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                // ✅ 새 예약 데이터 → MyPage _reservations 동기화
                widget.onReservationConfirmed?.call({
                  'title': widget.room.hostName,
                  'date': DateTime.now().toString().substring(0, 10).replaceAll('-', '.'),
                  'people': widget.room.quotePeople ?? '-',
                  'price': widget.room.quotePrice ?? '-',
                  'status': '완료',
                  'cat': widget.room.hostType,
                  'color': widget.room.color,
                });
                // ✅ 예약 확정 알림 추가
                kNotifs.insert(0, NotifItem(
                  id: 'notif_reserve_${DateTime.now().millisecondsSinceEpoch}',
                  type: 'quote',
                  title: '예약이 확정됐어요! 🎉',
                  body: '${widget.room.hostName}과의 예약이 확정됐어요. 즐거운 MT 되세요!',
                  time: '방금',
                  isRead: false,
                ));
              },
              style: ElevatedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: const Text('확인', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSheetItem(BuildContext ctx, IconData icon, Color color, String label) {
    return GestureDetector(
      onTap: () {
        Navigator.pop(ctx);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('$label 기능은 곧 추가될 예정이에요 🔜'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.primary,
          duration: const Duration(seconds: 2),
        ));
      },
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(width: 38, height: 38, decoration: BoxDecoration(color: color.withAlpha(26), borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: color, size: 18)),
            const SizedBox(width: 12),
            Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color == AppColors.mid ? AppColors.dark : color)),
          ],
        ),
      ),
    );
  }

  Widget _buildDateDivider(String label) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(children: [
      Expanded(child: Container(height: 1, color: AppColors.border)),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(label, style: const TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600)),
      ),
      Expanded(child: Container(height: 1, color: AppColors.border)),
    ]),
  );

  Widget _buildBubble(Map<String, dynamic> msg) {
    final isMe = msg['isMe'] == true;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMe) ...[
            Container(
              width: 32, height: 32,
              decoration: BoxDecoration(color: widget.room.color.withAlpha(31), borderRadius: BorderRadius.circular(10)),
              child: Icon(widget.room.icon, size: 15, color: widget.room.color),
            ),
            const SizedBox(width: 8),
          ],
          if (isMe)
            Padding(
              padding: const EdgeInsets.only(right: 6, bottom: 2),
              child: Text(msg['time'] as String, style: const TextStyle(fontSize: 10, color: AppColors.light)),
            ),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isMe ? AppColors.primary : AppColors.surface,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(isMe ? 16 : 4),
                  bottomRight: Radius.circular(isMe ? 4 : 16),
                ),
                border: isMe ? null : Border.all(color: AppColors.border, width: 1.5),
              ),
              child: Text(
                (msg['text'] ?? '') as String,
                style: TextStyle(fontSize: 13, color: isMe ? Colors.white : AppColors.dark, fontWeight: FontWeight.w600, height: 1.4),
              ),
            ),
          ),
          if (!isMe)
            Padding(
              padding: const EdgeInsets.only(left: 6, bottom: 2),
              child: Text(msg['time'] as String, style: const TextStyle(fontSize: 10, color: AppColors.light)),
            ),
        ],
      ),
    );
  }

  Widget _buildAttachItem(BuildContext ctx, IconData icon, Color bg, Color color, String label) {
    return GestureDetector(
      onTap: () {
        Navigator.pop(ctx);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('$label 첨부는 곧 지원될 예정이에요 🔜'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.primary,
          duration: const Duration(seconds: 2),
        ));
      },
      child: Column(
        children: [
          Container(
            width: 56, height: 56,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16), border: Border.all(color: color.withAlpha(51), width: 1.5)),
            child: Icon(icon, color: color, size: 26),
          ),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.mid)),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════
// 3. 견적 요청 페이지 (QuotePage) — 기존 유지
// ════════════════════════════════════════════════
