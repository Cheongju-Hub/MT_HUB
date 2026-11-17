import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import '../core/korean_text.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/reverse_data.dart' show openChatRoomId, payTarget, hostPhotoOf, parseWon;
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../services/chat_socket_service.dart';
import '../widgets/common.dart';
import '../widgets/confetti.dart';
import '../widgets/quote_sheet.dart';

class ChatRoomPage extends StatefulWidget {
  final ChatRoom room;
  final VoidCallback onBack;
  final VoidCallback? onOpenReservations; // 견적 수락 후 결제하러 예약 내역으로
  const ChatRoomPage({super.key, required this.room, required this.onBack, this.onOpenReservations});

  @override
  State<ChatRoomPage> createState() => _ChatRoomPageState();
}

class _ChatRoomPageState extends State<ChatRoomPage> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _socket = ChatSocketService(); // ✅ 실시간 수신 — 연결 실패해도 REST 폴백으로 계속 동작
  List<Map<String, dynamic>> _messages = [];
  final List<Map<String, dynamic>> _sending = []; // 보내는 중인 내 말풍선 (서버가 받기 전)
  final Map<Map<String, dynamic>, int> _sendBaseline = {}; // 보낼 때 화면에 있던 같은 글의 내 메시지 수
  bool _hasText = false; // ✅ 전송 버튼 활성/비활성 상태
  late final AppLifecycleListener _lifecycle;
  bool _isLoading = true;
  bool _loadFailed = false;
  // 'CLOSED' — 같은 요청의 다른 제안을 이미 수락해 더 고를 수 없는 제안 (화면에서만 쓰는 상태, quoteClosedForGuest)
  late String? _quoteStatus = quoteClosedForGuest(widget.room) ? 'CLOSED' : widget.room.quoteStatus;
  late String? _quotePrice = widget.room.quotePrice; // 사장님이 고치면 바로 바뀐다
  late String? _quoteDescription = widget.room.quoteDescription; // 수락·거절이 바로 보이도록 여기서 들고 있는다
  String? _paymentStatus; // 수락한 제안의 예약 결제 상태 — 결제 전이면 배너가 결제로 이끈다

  @override
  void initState() {
    super.initState();
    openChatRoomId.value = widget.room.id;
    // 이 방의 메시지 알림은 방을 열면 읽은 것 — 전에는 대화를 다 읽어도 종에 메시지 수만큼 안 읽음이 남았다
    WidgetsBinding.instance.addPostFrameCallback((_) => ApiService.markNotifsRead((n) => n.targetType == 'CHAT_ROOM' && n.targetId == widget.room.id));
    _fetchMessages();
    if (_quoteStatus == 'ACCEPTED' && widget.room.isGuest) _loadPaymentStatus();
    _socket.onReconnected = () => _fetchMessages(silent: true); // 끊긴 사이 온 메시지를 채운다
    _socket.connectAndSubscribe(widget.room.id, _onLiveMessage);
    _lifecycle = AppLifecycleListener(onResume: () {
      _socket.resume();
      _fetchMessages(silent: true);
    });
    _controller.addListener(() {
      final hasText = _controller.text.trim().isNotEmpty;
      if (hasText != _hasText) setState(() => _hasText = hasText);
    });
  }

  String _nowTimeStr() {
    final now = clock.now();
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

  Future<void> _fetchMessages({bool silent = false}) async {
    if (!silent) setState(() { _isLoading = true; _loadFailed = false; });
    try {
      final fetched = await ApiService.fetchMessages(widget.room.id);
      if (!mounted) return;
      setState(() {
        // 아직 보내는 중인 내 말풍선은 남긴다 — 앱 복귀·재연결로 다시 받을 때 사라져, 다시 보내 중복이 되곤 했다
        // 서버에 이미 들어간 것만 뺀다: 보낼 때보다 같은 글의 내 메시지가 늘었으면 들어간 것 ("네"를 또 보낼 때 앞의 "네"로 착각하지 않게)
        int mine(String text) => fetched.where((f) => f['isMe'] == true && f['text'] == text).length;
        final pending = _sending.where((m) => mine(m['text'] as String) <= (_sendBaseline[m] ?? 0));
        _messages = [...fetched, ...pending];
        _isLoading = false;
      });
    } catch (_) {
      if (!silent && mounted) setState(() { _isLoading = false; _loadFailed = true; });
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

  /// 첫 메시지 고르기 — 무엇부터 물어볼지 막막하지 않게 역할별로 자주 하는 말을 보여 준다
  Widget _emptyChat() {
    final suggestions = widget.room.isGuest
        ? const ['안녕하세요! 제안 잘 받았어요', '주차는 몇 대까지 가능한가요?', '인원이 조금 늘 수 있는데 괜찮을까요?', '입실·퇴실 시간이 궁금해요']
        : const ['안녕하세요! 요청 보고 연락드려요', '원하시는 시간대가 있으신가요?', '추가로 필요하신 게 있으면 말씀해주세요', '견적 금액은 조정 가능해요'];
    // 견적으로 열린 방은 대화가 없어도 제안서를 대화 첫머리에 보여 준다 — 채팅 목록 미리보기에는 견적 설명이 보이는데
    // 방에 들어가면 "첫 메시지를 보내…"만 있어 빈 방처럼 보였다(에뮬레이터 시연 3단계에서 발견)
    final hasQuote = _quotePrice != null;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasQuote) ...[
              _quoteCard(),
              const SizedBox(height: 22),
            ],
            Text(
              hasQuote && widget.room.isGuest ? '궁금한 점을 물어보고 일정을 맞춰보세요' : '첫 메시지를 보내 일정을 조율해보세요',
              style: const TextStyle(fontSize: 13, color: AppColors.mid, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8, runSpacing: 8,
              children: [
                for (final s in suggestions)
                  ActionChip(
                    label: Text(s, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
                    backgroundColor: AppColors.surface,
                    side: const BorderSide(color: AppColors.primary3, width: 1.5),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    onPressed: () {
                      _controller.text = s;
                      _sendMessage();
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String? _perPersonText() {
    final people = int.tryParse((widget.room.quotePeople ?? '').replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
    final price = parseWon(_quotePrice ?? '');
    if (people < 2 || price <= 0) return null;
    return '1인 약 ₩${formatWon(((price / people) / 100).round() * 100)}';
  }

  /// 빈 방 첫머리의 제안서 카드 — 금액·인원·기간·사장님 설명, 누르면 자세히 보고 수락·거절
  Widget _quoteCard() {
    final facts = [widget.room.quotePeople, widget.room.quotePeriod].whereType<String>().where((s) => s.isNotEmpty && s != '-').join(' · ');
    final description = (_quoteDescription ?? '').trim();
    final pending = _quoteStatus == null || _quoteStatus == 'PENDING';
    return Semantics(
      button: true,
      label: '${widget.room.isGuest ? '받은 제안' : '보낸 견적'} $_quotePrice, 자세히 보기',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: _showQuoteDetail,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.primary.withAlpha(51), width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.receipt_long_rounded, size: 16, color: AppColors.primary),
                const SizedBox(width: 6),
                Expanded(child: Text(
                  widget.room.isGuest ? '${widget.room.hostName}님의 제안서' : '보낸 견적서',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary),
                )),
                // 수락·거절 뒤에도 카드가 처음과 똑같아 아직 고르는 중처럼 보였다 — 상태를 붙인다
                if (_quoteStatus == 'ACCEPTED' || _quoteStatus == 'REJECTED' || _quoteStatus == 'CLOSED')
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: _quoteStatus == 'ACCEPTED' ? AppColors.green3 : AppColors.bg, borderRadius: BorderRadius.circular(8)),
                    child: Text(
                      switch (_quoteStatus) { 'ACCEPTED' => '수락함 ✓', 'CLOSED' => '마감', _ => widget.room.isGuest ? '거절함' : '선택 안 됨' },
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _quoteStatus == 'ACCEPTED' ? AppColors.successGreen : AppColors.light),
                    ),
                  ),
              ]),
              const SizedBox(height: 10),
              // 요청 상세의 제안 카드처럼 1인당 금액을 같이 — 단체 모임은 n분의 1로 비교한다
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 8,
                children: [
                  Text(_quotePrice!, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.dark)),
                  if (_perPersonText() case final each?)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(each, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
                    ),
                ],
              ),
              if (facts.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(keepWords(facts), style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600)),
              ],
              if (description.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(description, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: AppColors.dark, height: 1.5)),
              ],
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  widget.room.isGuest && pending ? '자세히 보고 수락하기' : '자세히 보기',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.primary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _sendMessage() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final sent = <String, dynamic>{'isMe': true, 'text': text, 'time': _nowTimeStr()};
    // 기록을 받기 전이면 같은 글이 몇 개였는지 모른다 — 기준을 0으로 두면 예전 "네"를 이 말로 착각해 말풍선이 사라졌다 → 보내기가 끝날 때까지 남긴다
    final unknownBaseline = _isLoading;
    _sendBaseline[sent] = unknownBaseline ? 1 << 30 : _messages.where((m) => m['isMe'] == true && m['text'] == text && !_sending.contains(m)).length;
    _sending.add(sent);
    setState(() {
      _messages.add(sent);
      _controller.clear();
    });
    // ✅ kChatRooms lastMessage/time 갱신 — 채팅 목록에 즉시 반영 (못 보내면 되돌린다)
    final roomIdx = kChatRooms.indexWhere((r) => r.id == widget.room.id);
    final before = roomIdx >= 0 ? kChatRooms[roomIdx] : null;
    if (roomIdx >= 0) {
      kChatRooms[roomIdx] = kChatRooms[roomIdx].copyWith(
        lastMessage: text,
        time: '방금',
      );
    }
    // 전송은 REST로 한다 — 성공·실패를 확실히 알 수 있고, 서버가 상대에게 실시간으로 전달한다
    ApiService.sendMessage(widget.room.id, text).then<void>((_) {
      _sending.remove(sent);
      _sendBaseline.remove(sent);
      // 기준을 모르고 남겨 둔 말풍선은, 그 사이 받은 기록에 이미 같은 글이 있으면 둘로 보인다 → 한 번 더 받아 정리
      if (unknownBaseline && mounted) _fetchMessages(silent: true);
    }).catchError((e) {
      _sending.remove(sent);
      _sendBaseline.remove(sent);
      // 목록 미리보기도 보내기 전으로 — 전에는 못 보낸 글이 "방금"으로 남았다
      final i = kChatRooms.indexWhere((r) => r.id == widget.room.id);
      if (before != null && i >= 0 && kChatRooms[i].lastMessage == text) kChatRooms[i] = before;
      if (!mounted) return;
      // 보내지 못한 말이 보낸 것처럼 남지 않게 되돌리고, 다시 보낼 수 있게 입력창에 넣어 준다
      setState(() {
        _messages.remove(sent);
        if (_controller.text.isEmpty) _controller.text = text;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ApiService.errorMessage(e, fallback: '메시지를 보내지 못했어요')),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: const Duration(seconds: 2),
      ));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  @override
  void dispose() {
    if (openChatRoomId.value == widget.room.id) openChatRoomId.value = null;
    _lifecycle.dispose();
    _socket.dispose();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) { if (!didPop && Visibility.of(context)) widget.onBack(); }, // 다른 탭에 가려져 있으면 닫지 않는다
      child: Scaffold(
      backgroundColor: AppColors.bg,
      resizeToAvoidBottomInset: true,
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(MediaQuery.textScalerOf(context).scale(58)), // 큰 글씨에서 잘리지 않게
        child: Container(
          decoration: const BoxDecoration(color: AppColors.surface, border: Border(bottom: BorderSide(color: AppColors.border))),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                children: [
                  IconButton(
  tooltip: '뒤로',
                    icon: const Icon(Icons.chevron_left, color: AppColors.mid, size: 26),
                    onPressed: widget.onBack,
                  ),
                  Container(
                    width: 38, height: 38,
                    decoration: BoxDecoration(color: widget.room.color.withAlpha(31), borderRadius: BorderRadius.circular(12)),
                    clipBehavior: Clip.antiAlias,
                    child: _avatar(18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(widget.room.hostName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark)),
                        Text(widget.room.postTitle ?? widget.room.hostType, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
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
            onTap: () {
              if (!_opensReservations) return _showQuoteDetail();
              payTarget.value = widget.room.postId;
              widget.onOpenReservations!();
            },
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
                // 결제 대기 안내는 길어서, 좁으면 "결제만 남았어요"가 통째로 다음 줄로 가게 (전에는 "남았어/요"로 끊겼다)
                Expanded(child: _quoteStatus == 'ACCEPTED' && widget.room.isGuest && _awaitingPayment
                    ? const Wrap(children: [
                        Text('제안을 수락했어요 · ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
                        Text('결제만 남았어요', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
                      ])
                    : Text(
                  switch (_quoteStatus) {
                    'ACCEPTED' => widget.room.isGuest ? '제안을 수락했어요 ✓' : '손님이 견적을 수락했어요 ✓',
                    'REJECTED' => widget.room.isGuest ? '거절한 제안이에요' : keepWords('이번에는 선택되지 않은 견적이에요'),
                    'CLOSED' => keepWords(quoteClosedReason(widget.room)),
                    _ => widget.room.isGuest ? '제안서가 도착했어요! 확인해보세요' : '보낸 견적서를 확인해보세요',
                  },
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary),
                )),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(8)),
                  child: Text(_awaitingPayment ? '결제하기' : _opensReservations ? '예약 내역' : '확인', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
          ),
          // 메시지 목록
          Expanded(
            child: _isLoading
              ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
              : _loadFailed
              ? ErrorView(message: '메시지를 불러오지 못했어요', onRetry: _fetchMessages)
              : _messages.isEmpty
              ? _emptyChat()
              : ListView.builder(
              controller: _scrollController,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              itemCount: _messages.length,
              itemBuilder: (ctx, i) {
                // 날짜가 바뀌는 메시지 앞에 구분선을 넣는다 — 방금 보낸 메시지는 date가 없고 오늘이다
                final day = _messages[i]['date'] as String? ?? _todayIso();
                final prev = i == 0 ? null : _messages[i - 1]['date'] as String? ?? _todayIso();
                return Column(
                  children: [
                    if (day != prev) _buildDateDivider(_dateLabel(day)),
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
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(24), border: Border.all(color: AppColors.border, width: 1.5)),
                    child: TextField(
                      controller: _controller,
                      onSubmitted: (_) => _sendMessage(),
                      // 키보드 "보내기"로 보내도 키보드를 닫지 않는다 — 이어서 쓰려면 매번 입력창을 다시 눌러야 했다 (에뮬레이터에서 발견)
                      onEditingComplete: () {},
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
                    child: Icon(Icons.send_rounded, color: _hasText ? Colors.white : AppColors.light, size: 20, semanticLabel: '보내기'),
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
                Container(width: 40, height: 40, decoration: BoxDecoration(color: widget.room.color.withAlpha(31), borderRadius: BorderRadius.circular(12)), clipBehavior: Clip.antiAlias, child: _avatar(20)),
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
            Text(widget.room.isGuest ? '받은 제안' : '보낸 견적', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
            const SizedBox(height: 14),
            // 머리글에 사장님·카테고리가 이미 있어 "서비스" 칸은 두지 않는다(값이 카테고리라 이름과 맞지 않았다)
            _buildQuoteRow(widget.room.isGuest ? '제안 금액' : '견적 금액', _quotePrice ?? '-'),
            _buildQuoteRow('인원', widget.room.quotePeople ?? '-'),
            _buildQuoteRow('기간', widget.room.quotePeriod ?? '-'),
            if (widget.room.quoteDeadline != null) _buildQuoteRow('유효기간', '${widget.room.quoteDeadline}까지'),
            // 사장님이 금액과 함께 보낸 설명 — 무엇이 포함된 가격인지
            if ((_quoteDescription ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12)),
                child: Text(_quoteDescription!.trim(), style: const TextStyle(fontSize: 13, color: AppColors.dark, height: 1.5)),
              ),
            ],
            const SizedBox(height: 16),
            // 이미 마감·수락·거절한 제안에서는 "수락하면 …" 안내가 맞지 않는다
            if (_quoteStatus == null || _quoteStatus == 'PENDING') Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.green3, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.green.withAlpha(76))),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, size: 14, color: AppColors.green),
                  const SizedBox(width: 8),
                  Expanded(child: Text(keepWords('수락하면 예약이 잡히고 요청은 마감돼요. 이어서 바로 결제할 수 있어요.'), style: const TextStyle(fontSize: 11, color: AppColors.green, fontWeight: FontWeight.w600, height: 1.5))),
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
                  switch (_quoteStatus) {
                    'ACCEPTED' => '손님이 견적을 수락했어요 ✓',
                    // 백엔드 L-05 이후에는 다른 제안이 수락돼 자동 거절된 견적도 REJECTED — 둘 다 맞는 말로
                    'REJECTED' => '이번에는 선택되지 않은 견적이에요',
                    _ => '손님의 응답을 기다리는 중이에요',
                  },
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.mid),
                ),
              ),
            // 사장님은 손님이 답하기 전까지 채팅에서 바로 견적을 고칠 수 있다
            if (!widget.room.isGuest && _quoteStatus == 'PENDING' && widget.room.quoteId != null) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    final saved = await showQuoteSheet(context, postId: widget.room.postId, quoteId: widget.room.quoteId,
                        price: int.tryParse((_quotePrice ?? '').replaceAll(RegExp(r'[^\d]'), '')), description: _quoteDescription);
                    if (!saved || !mounted) return;
                    final quotes = await ApiService.fetchMyQuotes().catchError((_) => <Map<String, dynamic>>[]);
                    final mine = quotes.where((q) => '${q['quoteId']}' == widget.room.quoteId).firstOrNull;
                    if (!mounted) return;
                    setState(() {
                      if (mine != null) {
                        _quotePrice = '₩${formatWon(mine['price'] as int)}';
                        _quoteDescription = mine['description'] as String?;
                      }
                    });
                    // 채팅 목록도 고친 금액으로 — 안 그러면 목록으로 돌아갔을 때 옛 금액("보낸 견적 ₩…")이 남는다
                    final i = kChatRooms.indexWhere((r) => r.id == widget.room.id);
                    if (mine != null && i >= 0) {
                      final old = kChatRooms[i];
                      kChatRooms[i] = old.copyWith(
                        quotePrice: _quotePrice,
                        quoteDescription: _quoteDescription,
                        lastMessage: old.lastMessage.startsWith('보낸 견적 ₩') ? '보낸 견적 $_quotePrice' : null,
                      );
                    }
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('견적을 수정했어요'),
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: AppColors.successGreen,
                    ));
                  },
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), side: const BorderSide(color: AppColors.primary, width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  child: const Text('견적 수정', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800)),
                ),
              ),
            ],
            if (widget.room.isGuest)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _quoteStatus == 'PENDING'
                          ? () {
                              Navigator.pop(ctx);
                              _rejectQuote();
                            }
                          : () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50), side: const BorderSide(color: AppColors.border, width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                      child: Text(
                        _quoteStatus == 'PENDING' ? '거절' : '닫기',
                        style: const TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _quoteStatus == 'PENDING'
                          ? () {
                              Navigator.pop(ctx);
                              _acceptQuote();
                            }
                          : null,
                      style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                      child: Text(
                        switch (_quoteStatus) {
                          'ACCEPTED' => '이미 수락됨',
                          'REJECTED' => '거절한 제안',
                          'CLOSED' => '마감된 요청',
                          _ => '제안 수락 ✓',
                        },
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
          const SizedBox(width: 12),
          // 실서버 기간은 "2026.11.15 (일) — 2026.11.16 (월)"처럼 길다 — 작은 폰·큰 글씨에서 넘치지 않게 줄바꿈
          Flexible(child: Text(value, textAlign: TextAlign.end, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark))),
        ],
      ),
    );
  }

  /// 상대 얼굴 자리 — 손님이 보는 방이면 사장님 서비스 사진, 없으면(사장님이 보는 손님 방 등) 아이콘
  late final String? _hostPhoto = widget.room.isGuest ? hostPhotoOf(widget.room.hostName, cat: widget.room.hostType) : null;
  Widget _avatar(double iconSize) => _hostPhoto != null ? AppImage(_hostPhoto) : Icon(widget.room.icon, size: iconSize, color: widget.room.color);

  bool _quoteBusy = false; // 수락·거절을 두 번 눌러도 한 번만 처리

  /// 수락한 게스트는 결제·취소가 있는 예약 내역으로 바로 간다
  bool get _opensReservations => _quoteStatus == 'ACCEPTED' && widget.room.isGuest && widget.onOpenReservations != null;

  Future<void> _acceptQuote() async {
    if (widget.room.quoteId == null || _quoteBusy) return;
    _quoteBusy = true;
    try {
      await ApiService.acceptQuote(widget.room.quoteId!);
    } catch (e) {
      _quoteBusy = false;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ApiService.errorMessage(e, fallback: '제안 수락에 실패했어요')),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: const Duration(seconds: 3),
      ));
      return;
    }
    _setQuoteStatus('ACCEPTED');
    if (mounted) setState(() => _paymentStatus = 'PENDING'); // 수락하면 예약이 생기고 결제가 남는다
    if (mounted) _showReservationConfirm();
  }

  /// 이 제안으로 만든 내 예약의 결제 상태 — 실패하면 배너는 예전처럼 "예약 내역"
  Future<void> _loadPaymentStatus() async {
    try {
      final list = await ApiService.fetchMyReservations();
      final r = list.where((e) => '${e['quoteId']}' == widget.room.quoteId).firstOrNull;
      if (mounted && r != null) setState(() => _paymentStatus = r['paymentStatus'] as String?);
    } catch (_) {}
  }

  bool get _awaitingPayment => _opensReservations && _paymentStatus == 'PENDING';

  void _setQuoteStatus(String status) {
    final i = kChatRooms.indexWhere((r) => r.id == widget.room.id);
    if (i >= 0) kChatRooms[i] = kChatRooms[i].copyWith(quoteStatus: status);
    if (mounted) setState(() => _quoteStatus = status);
  }

  Future<void> _rejectQuote() async {
    if (widget.room.quoteId == null || _quoteBusy) return;
    _quoteBusy = true;
    try {
      await ApiService.rejectQuote(widget.room.quoteId!);
    } catch (e) {
      _quoteBusy = false;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ApiService.errorMessage(e, fallback: '제안 거절에 실패했어요')),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: const Duration(seconds: 3),
      ));
      return;
    }
    _setQuoteStatus('REJECTED');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('제안을 거절했어요'),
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
        content: const ConfettiBurst(origin: Alignment(0, -0.7), child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_rounded, size: 56, color: AppColors.green),
            SizedBox(height: 16),
            Text('제안을 수락했어요! 🎉', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.dark)),
            SizedBox(height: 8),
            Text('결제하면 예약이 마무리돼요.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: AppColors.mid, height: 1.5)),
          ],
        )),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('나중에', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    payTarget.value = widget.room.postId;
                    widget.onOpenReservations?.call();
                  },
                  child: const Text('결제하러 가기', style: TextStyle(fontWeight: FontWeight.w900)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _todayIso() => clock.now().toIso8601String().substring(0, 10);

  String _dateLabel(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    final now = clock.now();
    final days = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
    if (days == 0) return '오늘';
    if (days == 1) return '어제';
    return d.year == now.year ? '${d.month}월 ${d.day}일' : '${d.year}년 ${d.month}월 ${d.day}일';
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
              clipBehavior: Clip.antiAlias,
              child: _avatar(15),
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
}

// ════════════════════════════════════════════════
// 3. 견적 요청 페이지 (QuotePage) — 기존 유지
// ════════════════════════════════════════════════
