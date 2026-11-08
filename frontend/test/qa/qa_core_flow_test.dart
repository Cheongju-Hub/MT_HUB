// 핵심 시연 흐름 — 내 요청글 수정 → 제안 수락 → 채팅 → 결제 → 리뷰 (Mock 모드 전용)
// flutter test test/qa/qa_core_flow_test.dart --dart-define=MOCK_MODE=true --timeout 60s
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/core/korean_text.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/models/user_session.dart';
import 'package:space_hub/services/api_service.dart';

import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('요청글 수정 → 제안 수락 → 채팅 → 결제 → 리뷰', (tester) async {
    setUpQaView(tester, folder: 'core_flow');
    await startLoggedIn(tester);
    // 내 요청글 + 도착한 제안 2개
    final start = DateTime.now().add(const Duration(days: 12));
    String day(DateTime d) => '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';
    final post = PostData(
      id: 'post-mine', title: '20명 펜션 찾아요', cat: '펜션', catEmoji: '🏡', loc: '충북 청주', count: '20명', budget: '100만원',
      bidCount: 2, authorName: UserSession.instance.name, authorBadge: '손님', detail: '바비큐 가능한 곳', deadline: day(start),
      schedule: '${day(start)} — ${day(start)}', tags: const ['바비큐'],
      bids: [
        BidItem(id: 'b1', hostName: '청주 숲속펜션', badge: '사장님', price: '₩800,000', message: '가능해요', time: '방금', color: Colors.green),
        BidItem(id: 'b2', hostName: '대청호 스테이', badge: '사장님', price: '₩900,000', message: '가능해요', time: '방금', color: Colors.blue),
      ],
    );
    ApiService.mockPutPost(post);
    kPosts.insert(0, post);

    await tab(tester, '탐색');
    await tapText(tester, '요청 보드');
    await tapText(tester, '내 요청');
    await shot(tester, '01_my_requests');
    await tapText(tester, '20명 펜션 찾아요');
    await shot(tester, '02_my_post');
    expect(find.text('요청 마감하기'), findsOneWidget);

    await tapText(tester, '요청 수정');
    await shot(tester, '03_edit_sheet');
    expect(find.textContaining('이미 받은 제안 2개는 바꾸기 전 조건 기준'), findsOneWidget); // 제안이 있는 글을 고칠 때 알려 준다
    expect(find.textContaining(' — '), findsNothing); // 하루짜리 일정은 날짜 하나
    await tester.enterText(find.byType(TextField).first, '25명 펜션 찾아요');
    await settle(tester); // 포커스 이동 스크롤이 끝난 뒤 누른다
    await tapText(tester, '저장하기');
    await settle(tester);
    await shot(tester, '04_after_edit');

    await tab(tester, '탐색');
    if (find.text('25명 펜션 찾아요').evaluate().isEmpty) await tapText(tester, '내 요청');
    await tapText(tester, '25명 펜션 찾아요');
    await shot(tester, '05_post_edited');
    // 제안이 여럿이면 평점순으로도 볼 수 있다
    await tapText(tester, '최저가순');
    await settle(tester);
    expect(find.text('평점순'), findsOneWidget);
    await tapText(tester, '평점순');
    await settle(tester);
    await tapText(tester, '최저가 수락');
    await shot(tester, '06_accept_sheet');
    // 수락하면 요청이 마감된다는 것과 무엇을 수락하는지(1인당·이용일)가 보인다
    expect(find.textContaining(keepWords('요청은 마감돼요')), findsOneWidget);
    expect(find.textContaining(keepWords('다른 제안 1개는 더 이상 고를 수 없어요')), findsOneWidget);
    expect(find.text('1인당'), findsOneWidget);
    expect(find.text('등록'), findsNothing);
    await tapText(tester, '제안 수락 ✓');
    await settle(tester, const Duration(seconds: 2));
    await shot(tester, '07_accepted');
    await tapText(tester, '채팅하기', last: true);
    await settle(tester, const Duration(seconds: 2));
    await shot(tester, '08_chat');

    await tab(tester, '마이');
    await tapText(tester, '예약 내역');
    await settle(tester);
    await shot(tester, '09_reservation');
    await tapText(tester, '결제하기', contains: false);
    await settle(tester);
    await shot(tester, '10_checkout');
    expect(find.text('청주 숲속펜션'), findsWidgets); // 누구에게 결제하는지 주문 정보에 보인다
    await tapText(tester, '카카오페이');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -900), warnIfMissed: false);
    await settle(tester);
    await tapText(tester, '주문 내용을 확인했으며');
    await tapText(tester, '결제', last: true);
    await settle(tester, const Duration(seconds: 4));
    await shot(tester, '11_paid');
    // 결제 후 → 예약 내역 → 리뷰 작성
    await tapText(tester, '확인', contains: false, last: true);
    await settle(tester);
    await shot(tester, '12_reservation_paid');
    await back(tester);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -500), warnIfMissed: false);
    await settle(tester);
    await tapText(tester, '리뷰 작성 대기');
    await shot(tester, '13_review_pending');
    await tapText(tester, '리뷰 쓰기');
    await shot(tester, '14_review_sheet');
    expect(find.textContaining(keepWords('이용은 어떠셨나요')), findsOneWidget); // 어느 사장님에 대한 리뷰인지 머리에 보인다
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('청주 숲속펜션')), findsOneWidget);
    // 키보드가 화면 아래를 크게 가려도(작은 폰) 시트가 넘치지 않고, 등록 버튼까지 스크롤로 닿아야 한다
    const keyboard = 500.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboard * 3);
    await settle(tester);
    await shot(tester, '14b_review_keyboard');
    expect(qaErrors.where((e) => e.contains('overflowed')), isEmpty);
    await tester.ensureVisible(find.text('리뷰 등록하기'));
    await settle(tester);
    expect(tester.getRect(find.text('리뷰 등록하기')).bottom, lessThanOrEqualTo(tester.view.physicalSize.height / 3 - keyboard));
    tester.view.resetViewInsets();
    await settle(tester);
    await tester.tap(find.byIcon(Icons.star_border_rounded).last, warnIfMissed: false);
    await settle(tester);
    await tapText(tester, '리뷰 등록하기');
    await settle(tester, const Duration(seconds: 2));
    await shot(tester, '15_review_done');
    // 리뷰 카드: 어느 업체에 쓴 리뷰인지(첫 줄) + 무엇을 이용했는지(둘째 줄) — 전에는 요청 제목만 보였다
    final reviewCard = find.ancestor(of: find.text('별점만 남겼어요'), matching: find.byType(Container)).first;
    expect(find.descendant(of: reviewCard, matching: find.text('청주 숲속펜션')), findsOneWidget);
    expect(find.descendant(of: reviewCard, matching: find.text('25명 펜션 찾아요')), findsOneWidget);
    writeQaReport();
  });
}
