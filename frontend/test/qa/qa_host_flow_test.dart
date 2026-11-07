// 호스트·요청 관리 흐름 (Mock 모드 전용)
// flutter test test/qa/qa_host_flow_test.dart --dart-define=MOCK_MODE=true --timeout 60s
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/models/user_session.dart';
import 'package:space_hub/services/api_service.dart';

import 'qa_harness.dart';

PostData _post(String id, String title, {required String author, int? userId, String status = 'RECRUITING'}) {
  final d = DateTime.now().add(const Duration(days: 12));
  final day = '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';
  return PostData(
    id: id, title: title, cat: '펜션', catEmoji: '🏡', loc: '충북 청주', count: '20명', budget: '100만원',
    bidCount: 0, authorName: author, authorBadge: '일반', detail: '바비큐 가능한 곳', deadline: day,
    schedule: '$day — $day', tags: const ['바비큐'], bids: [], status: status, userId: userId,
  );
}

void _add(PostData p) {
  ApiService.mockPutPost(p);
  kPosts.insert(0, p);
}

Future<void> _openBoard(WidgetTester tester, String title) async {
  await tab(tester, '탐색');
  await tapText(tester, '요청 보드');
  await settle(tester);
  await tapText(tester, title);
  await settle(tester);
}

void main() {
  setUpAll(loadQaFonts);
  tearDownAll(writeQaReport);

  testWidgets('호스트: 남의 요청에 견적을 보내면 다시 보낼 수 없고 보낸 견적에 남는다', (tester) async {
    setUpQaView(tester, folder: 'host_flow');
    await startLoggedIn(tester);
    _add(_post('post-other', '30명 워크숍 장소', author: '이웃 주민', userId: 9999));

    await _openBoard(tester, '30명 워크숍 장소');
    await tapText(tester, '이 요청에 견적 보내기');
    await settle(tester);
    await shot(tester, '01_quote_sheet');
    final fields = find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField));
    await tester.enterText(fields.first, '700000');
    await tester.enterText(fields.last, '바비큐장 포함이에요');
    await tapText(tester, '제출하기', last: true);
    await settle(tester, const Duration(seconds: 3));
    await shot(tester, '02_after_submit');
    expect(find.textContaining('견적을 보냈어요'), findsOneWidget);
    expect(find.text('이 요청에 견적 보내기'), findsNothing);

    final sent = await ApiService.fetchMyQuotes();
    expect(sent.single['postTitle'], '30명 워크숍 장소');
    Object? duplicate;
    try {
      await ApiService.createQuote(postId: 'post-other', price: 1, description: '또');
    } catch (e) {
      duplicate = e;
    }
    expect(duplicate, isA<ApiException>());
    await settle(tester, const Duration(seconds: 11));
  });

  testWidgets('마감된 요청에는 견적·수락 버튼이 없다', (tester) async {
    setUpQaView(tester, folder: 'host_flow');
    await startLoggedIn(tester);
    final closed = _post('post-closed', '마감된 요청 글', author: '이웃 주민', userId: 9999, status: 'CLOSED');
    _add(closed);

    await _openBoard(tester, '마감된 요청 글');
    await shot(tester, '03_closed_post');
    expect(find.text('마감된 요청이에요'), findsOneWidget);
    expect(find.text('모집중'), findsNothing);
    expect(find.text('마감'), findsOneWidget);
    expect(find.text('이 요청에 견적 보내기'), findsNothing);
    await settle(tester, const Duration(seconds: 11));
  });

  testWidgets('내 요청을 밀어 마감하면 사라지지 않고 마감으로 남는다', (tester) async {
    setUpQaView(tester, folder: 'host_flow');
    await startLoggedIn(tester);
    _add(_post('post-swipe', '밀어서 마감할 요청', author: UserSession.instance.name, userId: UserSession.instance.userId));

    await tab(tester, '마이');
    await settle(tester);
    await tapText(tester, '내 견적');
    await settle(tester);
    await shot(tester, '04_my_requests');
    await tester.drag(find.text('밀어서 마감할 요청'), const Offset(-500, 0));
    await settle(tester);
    await shot(tester, '05_close_dialog');
    await tapText(tester, '마감하기');
    await settle(tester, const Duration(seconds: 2));
    await shot(tester, '06_closed');
    expect(find.text('밀어서 마감할 요청'), findsOneWidget);
    expect(find.text('마감'), findsWidgets);
    expect(kPosts.firstWhere((p) => p.id == 'post-swipe').isOpen, isFalse);
    await settle(tester, const Duration(seconds: 11));
  });
}
