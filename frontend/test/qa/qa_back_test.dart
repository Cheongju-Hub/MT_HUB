// 안드로이드 뒤로가기 — 탭 안의 하위 화면은 탭을 벗어나지 않고 한 단계만 돌아간다 (Mock 모드 전용)
// flutter test test/qa/qa_back_test.dart --dart-define=MOCK_MODE=true --timeout 60s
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
      bidCount: 0, authorName: '이웃', authorBadge: '일반', detail: 'd', deadline: '2099.01.01', schedule: '2099.01.01 — 2099.01.01',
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
}
