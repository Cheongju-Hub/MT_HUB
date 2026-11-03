// QA 투어 — 처음 쓰는 사람처럼 앱을 돌며 화면을 캡처한다 (Mock 모드 전용)
// flutter test test/qa --dart-define=MOCK_MODE=true
// ※ 테스트 환경에는 컬러 이모지 글꼴이 없어서 이모지는 ⊠ 로 보인다 (실기기에서는 정상)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:space_hub/main.dart';

import 'qa_harness.dart';

Future<void> tab(WidgetTester tester, String label) async {
  final f = find.text(label);
  if (f.evaluate().isEmpty) return;
  await tester.tap(f.last, warnIfMissed: false); // 하단 탭바가 마지막에 그려진다
  await settle(tester);
}

/// 화면 안의 첫 스크롤 영역을 위로 밀어 아래쪽을 캡처
Future<void> scrollShot(WidgetTester tester, String name, {double by = 700}) async {
  final s = find.byType(Scrollable);
  if (s.evaluate().isEmpty) return;
  await tester.drag(s.first, Offset(0, -by), warnIfMissed: false);
  await shot(tester, name);
}

Future<void> back(WidgetTester tester) async {
  for (final icon in [Icons.chevron_left, Icons.chevron_left_rounded, Icons.arrow_back_ios_new_rounded, Icons.arrow_back_rounded, Icons.arrow_back]) {
    final f = find.byIcon(icon);
    if (f.evaluate().isNotEmpty) {
      await tester.tap(f.last, warnIfMissed: false);
      await settle(tester);
      return;
    }
  }
  final nav = tester.state<NavigatorState>(find.byType(Navigator).last);
  await nav.maybePop();
  await settle(tester);
}

void main() {
  setUpAll(loadQaFonts);

  testWidgets('QA 투어', (tester) async {
    SharedPreferences.setMockInitialValues({});
    setUpQaView(tester);

    await tester.pumpWidget(RepaintBoundary(key: qaRootKey, child: const SpaceHubApp()));
    await shot(tester, '01_onboarding_1');
    await tapText(tester, '다음');
    await shot(tester, '02_onboarding_2');
    await tapText(tester, '다음');
    await shot(tester, '03_onboarding_3');
    if (!await tapText(tester, '시작')) await tapText(tester, '다음');
    await shot(tester, '04_login');

    await tapText(tester, '데모로 둘러보기');
    await settle(tester, const Duration(seconds: 3));
    await shot(tester, '05_home');
    await scrollShot(tester, '06_home_scrolled');
    await scrollShot(tester, '07_home_bottom', by: 1400);

    // 알림 → 이동
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000), warnIfMissed: false);
    await settle(tester);
    if (await tapIcon(tester, Icons.notifications_none_rounded) || await tapIcon(tester, Icons.notifications_rounded)) {
      await shot(tester, '08_notifications');
      if (await tapText(tester, '새로운 견적이 도착했어요')) {
        await shot(tester, '09_notif_to_post');
        await back(tester);
      }
      if (await tapText(tester, '새 리뷰가 달렸어요')) {
        await shot(tester, '10_notif_to_service');
        await scrollShot(tester, '11_service_detail_scrolled', by: 900);
        await back(tester);
      }
      await back(tester);
    }

    await tab(tester, '탐색');
    await shot(tester, '12_search');
    await scrollShot(tester, '13_search_scrolled');

    await tab(tester, 'AI픽');
    await shot(tester, '14_aipick');

    await tab(tester, '채팅');
    await shot(tester, '15_chat');

    await tab(tester, '마이');
    await shot(tester, '16_my');
    await scrollShot(tester, '17_my_scrolled');

    for (final (menu, name) in [('예약 내역', '18_reservations'), ('찜 목록', '19_wishlist'), ('내 견적 요청', '20_my_quotes'), ('받은 예약 요청', '23_host_reservations'), ('내가 보낸 견적', '24_host_quotes')]) {
      await tab(tester, '마이');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000), warnIfMissed: false);
      await settle(tester);
      if (await tapText(tester, menu)) {
        await shot(tester, name);
        await back(tester);
      }
    }

    // 내 서비스 관리 → 서비스 제목 눌러 상세(호스트 보기)
    await tab(tester, '마이');
    if (await tapText(tester, '내 서비스 관리')) {
      await shot(tester, '22_host_services');
      if (await tapText(tester, '가평 숲속 독채 펜션')) {
        await shot(tester, '25_host_service_detail');
        await back(tester);
      }
      await back(tester);
    }

    // 설정(톱니) → 알림 설정 → 키워드 알림
    await tab(tester, '마이');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000), warnIfMissed: false);
    await settle(tester);
    if (await tapIcon(tester, Icons.settings_outlined) && await tapText(tester, '알림 설정')) {
      await shot(tester, '21_alarm_settings');
      await tester.enterText(find.byType(TextField).first, '워크숍');
      await tapText(tester, '추가', contains: false);
      await shot(tester, '21b_alarm_keyword_added');
    }

    writeQaReport();
  });
}
