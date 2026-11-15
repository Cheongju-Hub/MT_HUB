// 호스트·요청 관리 흐름 (Mock 모드 전용)
// flutter test test/qa/qa_host_flow_test.dart --dart-define=MOCK_MODE=true --timeout 60s
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/core/korean_text.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/models/user_session.dart';
import 'package:space_hub/services/api_service.dart';

import 'qa_harness.dart';

PostData _post(String id, String title, {required String author, int? userId, String status = 'RECRUITING'}) {
  final d = DateTime.now().add(const Duration(days: 12));
  final day = '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';
  return PostData(
    id: id, title: title, cat: '펜션', catEmoji: '🏡', loc: '충북 청주', count: '20명', budget: '100만원',
    bidCount: 0, authorName: author, authorBadge: '손님', detail: '바비큐 가능한 곳', deadline: day,
    schedule: '$day — $day', tags: const ['바비큐'], bids: [], status: status, userId: userId,
  );
}

void _add(PostData p) {
  ApiService.mockPutPost(p);
  kPosts.insert(0, p);
}

Future<void> _openBoard(WidgetTester tester, String title, {bool asHost = false}) async {
  await tab(tester, '탐색');
  await tapText(tester, '요청 보드');
  await settle(tester);
  // 내 요청이 있으면 보드가 내 요청 탭으로 열린다
  if (find.text(title).evaluate().isEmpty) await tapText(tester, '다른 요청');
  await settle(tester);
  await tapText(tester, title);
  await settle(tester);
  // 데모 계정은 손님 모드로 시작한다 — 손님 모드에선 견적 버튼 대신 "사장님 모드로"가 나온다 (Q312)
  if (asHost && find.text('사장님 모드로').evaluate().isNotEmpty) {
    await tapText(tester, '사장님 모드로', contains: false);
    await settle(tester);
  }
}

void main() {
  setUpAll(loadQaFonts);
  tearDownAll(writeQaReport);

  testWidgets('사장님: 남의 요청에 견적을 보내면 다시 보낼 수 없고 보낸 견적에 남는다', (tester) async {
    setUpQaView(tester, folder: 'host_flow');
    await startLoggedIn(tester);
    _add(_post('post-other', '30명 워크숍 장소', author: '이웃 주민', userId: 9999));

    await _openBoard(tester, '30명 워크숍 장소', asHost: true);
    await tapText(tester, '이 요청에 견적 보내기');
    await settle(tester);
    await shot(tester, '01_quote_sheet');
    final fields = find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField));
    await tester.enterText(fields.first, '700000');
    await settle(tester);
    // 손님 조건과 비교한 금액 풀이 (20명 · 예산 100만원)
    expect(find.textContaining(keepWords('1인 약 ₩35,000')), findsOneWidget);
    expect(find.textContaining(keepWords('예산보다 30% 낮아요')), findsOneWidget);
    await shot(tester, '01b_quote_price_hint');
    await tester.enterText(fields.last, '바비큐장 포함이에요');
    await tapText(tester, '제출하기', last: true);
    await settle(tester, const Duration(seconds: 3));
    // 보낸 순간: 금액과 경쟁 위치, 열린 채팅방으로 가는 길을 보여 주는 창 → 확인
    await shot(tester, '02a_quote_sent');
    expect(findTextLoose('견적을 보냈어요!'), findsOneWidget);
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('₩700,000')), findsOneWidget);
    expect(find.text('채팅방 열기'), findsOneWidget);
    await tapText(tester, '확인', contains: false, last: true);
    await shot(tester, '02_after_submit');
    expect(find.textContaining('보낸 견적 ₩700,000'), findsOneWidget);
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

    // 수락 전까지 금액을 고칠 수 있다
    await tapText(tester, '보낸 견적');
    await settle(tester);
    await shot(tester, '02b_edit_sheet');
    final edit = find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField));
    expect(tester.widget<TextField>(edit.first).controller!.text, '700,000');
    await tester.enterText(edit.first, '650000');
    await tapText(tester, '수정하기', contains: false);
    await settle(tester, const Duration(seconds: 3));
    await shot(tester, '02c_after_edit');
    expect(find.textContaining('보낸 견적 ₩650,000'), findsOneWidget);
    expect((await ApiService.fetchMyQuotes()).single['price'], 650000);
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
    await tapText(tester, '내 요청');
    await settle(tester);
    await shot(tester, '04_my_requests');
    await tester.drag(find.text('밀어서 마감할 요청'), const Offset(-500, 0));
    await settle(tester);
    await shot(tester, '05_close_dialog');
    expect(find.textContaining('수락할 수 없게 돼요'), findsNothing); // 제안이 없는 요청이라 받은 제안 안내는 없다
    await tapText(tester, '마감하기');
    await settle(tester, const Duration(seconds: 2));
    await shot(tester, '06_closed');
    expect(find.text('밀어서 마감할 요청'), findsOneWidget);
    expect(find.text('마감'), findsWidgets);
    expect(kPosts.firstWhere((p) => p.id == 'post-swipe').isOpen, isFalse);
    await settle(tester, const Duration(seconds: 11));
  });

  testWidgets('찜한 요청글을 찜 목록에서 다시 볼 수 있다', (tester) async {
    setUpQaView(tester, folder: 'host_flow');
    await startLoggedIn(tester);
    _add(_post('post-wish', '찜해 둔 요청글', author: '이웃 주민', userId: 9999));

    await _openBoard(tester, '찜해 둔 요청글');
    await tester.tap(find.byIcon(Icons.bookmark_border_rounded).last);
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);

    await tab(tester, '마이');
    await settle(tester);
    await tapText(tester, '찜 목록', last: true);
    await settle(tester);
    await shot(tester, '07_wishlist_post');
    expect(find.text('찜해 둔 요청글'), findsOneWidget);

    await tapText(tester, '찜해 둔 요청글');
    await settle(tester);
    expect(find.text('상세 내용'), findsOneWidget);
    await settle(tester, const Duration(seconds: 11));
  });
}
