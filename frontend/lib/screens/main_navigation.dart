import 'package:flutter/material.dart';
import 'dart:async';
import '../core/theme.dart';
import '../models/models.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';
import 'main_page.dart';
import 'search_page.dart';
import 'ai_pick_page.dart';
import 'chat_page.dart';
import 'my_page.dart';
import 'quote_page.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentIndex = 0;
  String _searchCategory = '전체';
  String _searchQuery = '';
  // ✅ 채팅 unread — ChatPage가 실제 채팅방 조회 후 onUnreadChanged로 갱신
  int _chatUnread = 0;
  String? _chatInitialHost; // ✅ 서비스 상세 → 채팅방 자동 오픈용
  int _myPageRefreshTick = 0; // ✅ 마이 탭 진입 시마다 증가 → 예약/견적 등을 최신 상태로 재조회

  // ✅ 탭별 ScrollController — 더블탭 시 스크롤 top
  final Map<int, ScrollController> _scrollControllers = {
    0: ScrollController(), // 홈
    1: ScrollController(), // 탐색
    3: ScrollController(), // 채팅
    4: ScrollController(), // 마이페이지
  };

  void _onTabTapped(int index) {
    if (_currentIndex == index) {
      // ✅ 같은 탭 클릭 → 스크롤 맨 위로
      final ctrl = _scrollControllers[index];
      if (ctrl != null && ctrl.hasClients) {
        ctrl.animateTo(0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
      return;
    }
    setState(() {
      _currentIndex = index;
      // ✅ 즉시예약 등 다른 화면에서 예약을 완료하고 마이 탭으로 돌아올 때
      // MyPage가 AutomaticKeepAliveClientMixin으로 살아있어 initState가 다시 안 불리는 문제 보완
      if (index == 4) _myPageRefreshTick++;
    });
  }

  void _navigateToSearchWithCategory(String category, {String query = '', String? mode}) {
    // ✅ GlobalKey로 _SearchPageState에 직접 접근 — _pages 전체 재생성 없이 카테고리 업데이트
    // IndexedStack은 그대로 유지 → MainPage/ChatPage 등 불필요한 didUpdateWidget 호출 없음
    _searchPageKey.currentState?.updateCategory(category, query: query, mode: mode);
    setState(() {
      _searchCategory = category; // _pages 재생성 시 초기값으로 사용 (앱 재시작 등 대비)
      _searchQuery = query;
      _currentIndex = 1;
    });
  }

  // ✅ 채팅 탭 이동 — 실제 채팅방은 호스트가 게시글에 견적을 제출하는 순간 백엔드가 자동 생성하므로
  // 여기서 로컬로 채팅방을 만들지 않는다. 없으면 안내만 하고 이동하지 않음.
  Future<void> _navigateToChat(String hostName) async {
    var exists = kChatRooms.any((r) => r.hostName == hostName);
    if (!exists) {
      // ✅ 캐시가 오래됐을 수 있음 (예: 방금 견적이 도착해 채팅방이 막 생성된 직후) — 한 번 더 확인
      try {
        final rooms = await ApiService.fetchChatRooms();
        kChatRooms
          ..clear()
          ..addAll(rooms);
        exists = kChatRooms.any((r) => r.hostName == hostName);
      } catch (_) {}
    }
    if (!exists) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('채팅은 호스트가 견적을 보내야 열려요. 견적이 도착하면 자동으로 채팅방이 생겨요!'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: Duration(seconds: 3),
      ));
      return;
    }
    setState(() {
      _chatInitialHost = hostName;
      _currentIndex = 3;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _chatInitialHost = null);
    });
  }

  // ✅ 새 견적 추가 대기 목록 — MyPage 탭 진입 시 반영
  Map<String, String>? _pendingNewQuote;
  Map<String, dynamic>? _pendingNewReservation; // ✅ 채팅 견적 수락 → 예약 내역 동기화
  String? _pendingMyPageSubPage; // ✅ 마이페이지 특정 서브페이지로 이동 요청

  void _pushQuotePage() {
    Navigator.of(context).push(
      SlideRoute(
        page: QuotePage(
          onBack: () => Navigator.pop(context),
          onSuccess: (newQuote) {
            // ✅ onBack에서 이미 Navigator.pop 처리됨
            // ✅ 게시글 목록에 실시간 추가
            kNotifs.insert(0, NotifItem(
              id: 'notif_new_${DateTime.now().millisecondsSinceEpoch}',
              type: 'quote',
              title: '견적 요청이 등록됐어요!',
              body: '${newQuote['title'] ?? '새 견적'}이 등록됐어요. 호스트들의 연락을 기다려보세요!',
              time: '방금',
              isRead: false,
            ));
            kPosts.insert(0, PostData(
              id: 'post_new_${DateTime.now().millisecondsSinceEpoch}',
              title: newQuote['title'] ?? '새 견적 요청',
              cat: newQuote['cat']?.replaceAll(RegExp(r'[^ -~]'), '').trim() ?? '기타',
              catEmoji: newQuote['cat']?.split(' ').first ?? '📋',
              loc: newQuote['region'] ?? '전국',
              count: '${newQuote['headcount'] ?? '-'}명',
              budget: newQuote['budget'] != null && newQuote['budget'] != '0'
                  ? '${(int.tryParse(newQuote['budget']!) ?? 0) ~/ 10000}만원 이하'
                  : '제한 없음',
              bidCount: 0,
              authorName: UserSession.instance.name,
              authorBadge: '일반',
              deadline: DateTime.now().add(const Duration(days: 7))
                  .toString().substring(0, 10).replaceAll('-', '.'),
              schedule: newQuote['schedule'] != '미정' ? newQuote['schedule'] : null,
              detail: newQuote['detail'] ?? '',
              tags: newQuote['tags'] != null && newQuote['tags']!.isNotEmpty
                  ? newQuote['tags']!.split(',').where((t) => t.isNotEmpty).toList()
                  : [],
              bids: [],
              userId: UserSession.instance.userId, // ✅ 없으면 내 글인데도 "견적 보내기" 버튼이 떠서 오류 발생
            ));
            // ✅ 마이페이지 내 견적에 실시간 추가 (전역 kMyQuotes)
            kMyQuotes.insert(0, {
              'title': newQuote['title'] ?? '새 견적 요청',
              'cat': newQuote['cat'] ?? '📋 기타',
              'date': DateTime.now().toString().substring(0, 10).replaceAll('-', '.'),
              'status': '모집중',
              'bids': '0',
              'budget': newQuote['budget'] ?? '-',
            });
            _pendingNewQuote = newQuote;
            _pendingMyPageSubPage = 'quotes'; // ✅ 마이페이지 > 내 견적 서브페이지 지정
            // ✅ 마이페이지(탭 4)로 이동 — 방금 등록한 견적 바로 확인
            _onTabTapped(4);
            // ✅ 성공 메시지 + pending 초기화
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                setState(() { _pendingNewQuote = null; _pendingMyPageSubPage = null; });
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Row(children: [
                    const Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text('견적 요청이 등록됐어요! 호스트 견적을 기다려보세요', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
                  ]),
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: AppColors.green,
                  duration: const Duration(seconds: 3),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ));
              }
            });
          },
        ),
      ),
    );
  }

  @override
  void dispose() {
    for (final c in _scrollControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ✅ 페이지별 GlobalKey — IndexedStack에서 위젯 인스턴스를 안정적으로 유지
  // setState 시 _pages가 재생성되어도 Key가 같으면 Flutter가 동일 State를 재사용
  final _mainPageKey    = GlobalKey();
  final _searchPageKey  = GlobalKey<SearchPageState>(); // ✅ 타입 지정 → 직접 State 접근 가능
  final _aiPickPageKey  = GlobalKey();
  final _chatPageKey    = GlobalKey<ChatPageState>();
  final _myPageKey      = GlobalKey();

  List<Widget> get _pages => [
    MainPage(
      key: _mainPageKey,
      onNavigateToQuote: () {
        if (_currentIndex == 0) {
          _pushQuotePage(); // 이미 홈 탭 — 바로 push
        } else {
          _onTabTapped(0);
          Future.microtask(() => _pushQuotePage()); // 탭 이동 후 push
        }
      },
      onNavigateToSearch: () => _onTabTapped(1),
      onNavigateToAiPick: () => _onTabTapped(2),
      onNavigateToSearchWithCategory: _navigateToSearchWithCategory,
      onNavigateToChat: _navigateToChat, // ✅ 홈 서비스 상세에서 채팅 연결
    ),
    SearchPage(
      key: _searchPageKey,
      initialCategory: _searchCategory,
      initialQuery: _searchQuery,
      onNavigateToQuote: _pushQuotePage,
      onNavigateToChat: _navigateToChat,
    ),
    AiPickPage(key: _aiPickPageKey, onNavigateToQuote: _pushQuotePage, onNavigateToSearch: () => _onTabTapped(1), onNavigateToChat: _navigateToChat),
    ChatPage(
      key: _chatPageKey,
      onUnreadChanged: (count) => setState(() => _chatUnread = count),
      initialHostName: _chatInitialHost,
      onReservationConfirmed: (r) {
        setState(() {
          _pendingNewReservation = r;
          _onTabTapped(4);
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _pendingNewReservation = null);
        });
      },
    ),
    MyPage(key: _myPageKey, newQuote: _pendingNewQuote, newReservation: _pendingNewReservation, onNavigateToSearch: () => _onTabTapped(1), onNavigateToChat: _navigateToChat, initialSubPage: _pendingMyPageSubPage, refreshTrigger: _myPageRefreshTick),
  ];

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        // ✅ 홈 탭 아니면 홈으로 이동
        if (_currentIndex != 0) {
          setState(() => _currentIndex = 0);
          return;
        }
        // ✅ 홈 탭에서 뒤로가기 → 앱 종료 확인
        final leave = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text('앱 종료', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            content: const Text('MT Hub를 종료할까요?', style: TextStyle(fontSize: 13, color: AppColors.mid)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('취소', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700)),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('종료', style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ) ?? false;
        if (leave && context.mounted) {
          // Flutter 권장 방식: Navigator.pop이 canPop:false면 동작 안 하므로 SystemNavigator 사용
          // ignore: use_build_context_synchronously
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
      body: SafeArea(
        child: IndexedStack(
          // ✅ key 고정 — SearchPage didUpdateWidget으로 카테고리/쿼리 반영
          // ValueKey 제거: 변경 시마다 IndexedStack 전체 재생성되는 버그 방지
          index: _currentIndex,
          children: _pages,
        ),
      ),
      bottomNavigationBar: Container(
        margin: const EdgeInsets.only(left: 16, right: 16, bottom: 24),
        height: 72,
        decoration: BoxDecoration(
          color: AppColors.surface.withAlpha(240),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.border.withAlpha(153), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withAlpha(26),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildCustomTab(icon: Icons.roofing_rounded, label: '홈', index: 0),
            _buildCustomTab(icon: Icons.search_rounded, label: '탐색', index: 1),
            _buildCentralPrimaryTab(index: 2),
            _buildCustomTab(icon: Icons.chat_bubble_outline_rounded, label: '채팅', index: 3, badgeCount: _chatUnread), // ✅ 실제 연동
            _buildCustomTab(icon: Icons.person_outline_rounded, label: '마이', index: 4),
          ],
        ),
      ),
      ), // Scaffold
    ); // PopScope
  }

  Widget _buildCustomTab({required IconData icon, required String label, required int index, int badgeCount = 0}) {
    final isSelected = _currentIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => _onTabTapped(index),
        behavior: HitTestBehavior.opaque,
        child: AnimatedScale(
          scale: isSelected ? 1.05 : 1.0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutBack,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    icon,
                    color: isSelected ? AppColors.primary : AppColors.light,
                    size: isSelected ? 24 : 22,
                  ),
                  // ✅ 안읽음 뱃지
                  if (badgeCount > 0)
                    Positioned(
                      right: -6,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(color: AppColors.orange, shape: BoxShape.circle),
                        constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                        child: Text('$badgeCount', style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900), textAlign: TextAlign.center),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                  color: isSelected ? AppColors.primary : AppColors.mid,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCentralPrimaryTab({required int index}) {
    final isSelected = _currentIndex == index;
    return GestureDetector(
      onTap: () => _onTabTapped(index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        padding: EdgeInsets.symmetric(horizontal: isSelected ? 20 : 14, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.primary3,
          borderRadius: BorderRadius.circular(18),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppColors.primary.withAlpha(76),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  )
                ]
              : [],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_awesome, color: isSelected ? Colors.white : AppColors.primary, size: 18),
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: isSelected ? 42 : 0,
              child: ClipRRect(
                child: const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Text(
                    'AI픽',
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════
// 알림 페이지 (NotificationPage)
// ════════════════════════════════════════════════

