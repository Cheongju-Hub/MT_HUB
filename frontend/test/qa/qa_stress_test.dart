// 극단값 데이터 — 긴 제목·이름, 큰 금액, 많은 제안에서 화면이 깨지지 않는지 (Mock 모드 전용)
// flutter test test/qa/qa_stress_test.dart --dart-define=MOCK_MODE=true --timeout 60s
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/models/reverse_data.dart';
import 'package:space_hub/models/user_session.dart';
import 'package:space_hub/services/api_service.dart';

import 'qa_harness.dart';

const _long = '충청북도 청주시 상당구 아주 긴 이름을 가진 단체 모임 공간을 찾고 있습니다 정말 길어요 끝까지 잘 보이나요';
const _word = 'AVeryLongUnbrokenHostNameWithoutAnySpacesThatCouldBreakTheLayoutEverywhere';

List<BidItem> _bids() => [
  for (var i = 0; i < 6; i++)
    BidItem(id: 'stress-bid-$i', hostName: i.isEven ? _long : _word, badge: '사장님', price: '₩${i + 1}9,999,000', message: _long * 3, time: '방금', color: Colors.blue),
];

void main() {
  setUpAll(loadQaFonts);

  testWidgets('긴 값으로 주요 화면을 둘러본다', (tester) async {
    setUpQaView(tester, folder: 'stress');
    await startLoggedIn(tester);
    final me = PostData(
      id: 'stress-mine', title: _long, cat: '펜션', catEmoji: '🏡', loc: _long, count: '100000명', budget: '99999만원',
      bidCount: 6, authorName: UserSession.instance.name, authorBadge: '일반', detail: _long * 8, deadline: '2099.12.31',
      schedule: '2099.12.31 — 2099.12.31', tags: const [_long, _word, '바비큐'], bids: _bids(), userId: UserSession.instance.userId,
    );
    final other = PostData(
      id: 'stress-other', title: _word, cat: '펜션', catEmoji: '🏡', loc: _word, count: '100000명', budget: '99999만원',
      bidCount: 0, authorName: _word, authorBadge: '일반', detail: _word, deadline: '2099.12.31',
      schedule: '2099.12.31 — 2099.12.31', tags: const [_word], bids: [], userId: 9999,
    );
    for (final p in [other, me]) {
      ApiService.mockPutPost(p);
      kPosts.insert(0, p);
    }
    postsRevision.value++;

    await tab(tester, '홈');
    await settle(tester);
    await shot(tester, '01_home');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -700), warnIfMissed: false);
    await settle(tester);
    await shot(tester, '02_home_scrolled');

    await tab(tester, '탐색');
    await tapText(tester, '요청 보드');
    await settle(tester);
    await shot(tester, '03_board');
    await tapText(tester, '내 요청');
    await settle(tester);
    await shot(tester, '04_my_board');
    await tapText(tester, '충청북도 청주시');
    await settle(tester);
    await shot(tester, '05_my_post');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -900), warnIfMissed: false);
    await settle(tester);
    await shot(tester, '06_bids');
    await tapText(tester, '수락', last: true);
    await settle(tester);
    await shot(tester, '07_accept_sheet');
    await tapText(tester, '제안 수락 ✓');
    await settle(tester, const Duration(seconds: 2));
    await shot(tester, '08_accepted');
    await tapText(tester, '채팅하기', last: true);
    await settle(tester, const Duration(seconds: 2));
    await shot(tester, '09_chat_room');
    await tester.enterText(find.byType(TextField).last, _word * 3);
    await settle(tester);
    await tester.tap(find.byIcon(Icons.send_rounded));
    await settle(tester);
    await shot(tester, '10_long_message');
    await tester.binding.handlePopRoute();
    await settle(tester);
    await shot(tester, '11_chat_list');

    await tab(tester, '마이');
    await settle(tester);
    await tapText(tester, '예약 내역');
    await settle(tester);
    await shot(tester, '12_reservations');
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tapText(tester, '내 요청');
    await settle(tester);
    await shot(tester, '13_my_requests');
    await settle(tester, const Duration(seconds: 11));
    writeQaReport();
  });
}
