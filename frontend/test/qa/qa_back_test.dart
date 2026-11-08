// 안드로이드 뒤로가기 — 탭 안의 하위 화면은 탭을 벗어나지 않고 한 단계만 돌아간다 (Mock 모드 전용)
// flutter test test/qa/qa_back_test.dart --dart-define=MOCK_MODE=true --timeout 60s
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/services/api_service.dart';

import 'qa_harness.dart';

Future<void> _pressBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await settle(tester);
}

void main() {
  setUpAll(loadQaFonts);

  testWidgets('마이 하위 화면에서 뒤로가기 → 마이', (tester) async {
    setUpQaView(tester, folder: 'flow_back');
    await startLoggedIn(tester);
    await tab(tester, '마이');
    await tapText(tester, '예약 내역');
    await settle(tester);
    expect(find.text('마이페이지'), findsNothing);
    await _pressBack(tester);
    await shot(tester, '01_my_after_back');
    expect(find.text('마이페이지'), findsOneWidget);
    await settle(tester, const Duration(seconds: 11));
  });

  testWidgets('탐색의 요청 상세에서 뒤로가기 → 요청 보드', (tester) async {
    setUpQaView(tester, folder: 'flow_back');
    await startLoggedIn(tester);
    final post = PostData(
      id: 'post-back', title: '뒤로가기 확인 글', cat: '펜션', catEmoji: 'x', loc: '청주', count: '20명', budget: '100만원',
      bidCount: 0, authorName: '이웃', authorBadge: '손님', detail: 'd', deadline: '2099.01.01', schedule: '2099.01.01 — 2099.01.01',
      tags: const [], bids: [], userId: 9999,
    );
    ApiService.mockPutPost(post);
    kPosts.insert(0, post);
    await tab(tester, '탐색');
    await tapText(tester, '요청 보드');
    await tapText(tester, '다른 요청'); // 내 요청이 있으면 내 요청 탭부터 열린다
    await settle(tester);
    await tapText(tester, '뒤로가기 확인 글');
    await settle(tester);
    expect(find.text('상세 내용'), findsOneWidget);
    await _pressBack(tester);
    await shot(tester, '02_board_after_back');
    expect(find.text('상세 내용'), findsNothing);
    expect(find.text('요청 보드'), findsWidgets);
    await settle(tester, const Duration(seconds: 11));
  });

  testWidgets('상세를 열어 둔 탭을 떠나면 뒤로가기가 그 상세를 닫지 않는다', (tester) async {
    setUpQaView(tester, folder: 'flow_back');
    await startLoggedIn(tester);
    await tab(tester, '탐색');
    await tapText(tester, '요청 보드');
    await tapText(tester, '다른 요청'); // 내 요청이 있으면 내 요청 탭부터 열린다
    await settle(tester);
    await tapText(tester, '뒤로가기 확인 글');
    await settle(tester);
    await tab(tester, '마이');
    await settle(tester);
    await _pressBack(tester); // 마이 → 홈
    await tab(tester, '탐색');
    await settle(tester);
    await shot(tester, '03_detail_kept');
    expect(find.text('상세 내용'), findsOneWidget);
    await settle(tester, const Duration(seconds: 11));
  });

  // 홈에서 연 요청 상세·알림 목록 — 뒤로가기 한 번이 상세만 닫아야 한다
  // (11/8 에뮬레이터: 상세는 닫히면서 "앱 종료" 확인 창까지 같이 떴다. 홈 탭이 TabBackHandler가 아니었다)
  testWidgets('홈의 요청 상세·알림에서 뒤로가기 → 홈 (앱 종료 창이 뜨지 않는다)', (tester) async {
    setUpQaView(tester, folder: 'flow_back');
    await startLoggedIn(tester);
    await tester.scrollUntilVisible(find.text('제안 2개 비교하고 고르기'), 300, scrollable: find.byType(Scrollable).first); // 작은 화면에서는 아래에 있다
    expect(await tapText(tester, '제안 2개 비교하고 고르기'), isTrue);
    await settle(tester);
    expect(find.text('상세 내용'), findsOneWidget);
    await _pressBack(tester);
    await shot(tester, '04_home_after_detail_back');
    expect(find.text('상세 내용'), findsNothing);
    expect(find.text('앱 종료'), findsNothing);

    await tester.tap(find.bySemanticsLabel(RegExp(r'^알림')).first);
    await settle(tester);
    expect(find.text('전체 읽음'), findsOneWidget);
    await _pressBack(tester);
    await shot(tester, '05_home_after_notif_back');
    expect(find.text('전체 읽음'), findsNothing);
    expect(find.text('앱 종료'), findsNothing);
    await settle(tester, const Duration(seconds: 11));
  });
}
