// QA 투어 — 처음 쓰는 사람처럼 앱의 주요 화면을 한 바퀴 돌며 캡처한다 (Mock 모드 전용)
// 기본 폰 / 작은 폰(360x640) / 큰 글씨(1.3배) 세 가지로 돌려 레이아웃 넘침을 잡는다.
// flutter test test/qa/qa_tour_test.dart --dart-define=MOCK_MODE=true
// ※ 테스트 환경에는 컬러 이모지 글꼴이 없어서 이모지는 ⊠ 로 보인다 (실기기에서는 정상)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:space_hub/main.dart';
import 'package:space_hub/screens/search_page.dart';

import 'qa_harness.dart';

Future<void> runTour(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(RepaintBoundary(key: qaRootKey, child: const SpaceHubApp()));
  await shot(tester, '01_onboarding_1');
  await tapText(tester, '다음');
  await shot(tester, '02_onboarding_2');
  await tapText(tester, '다음');
  await shot(tester, '03_onboarding_3');
  if (!await tapText(tester, '시작')) await tapText(tester, '다음');
  await shot(tester, '04_login');
  // 앱(웹이 아닌 곳)·Mock에서는 소셜 로그인이 안 되므로 이메일 가입이 주 버튼이다
  expect(find.text('카카오로 시작하기'), findsNothing);
  expect(find.text('이메일로 가입하고 시작하기'), findsOneWidget);

  await tapText(tester, '데모로 둘러보기');
  await settle(tester, const Duration(seconds: 3));
  await shot(tester, '05_home');
  await scrollShot(tester, '06_home_scrolled');
  await scrollShot(tester, '07_home_bottom', by: 1400);
  // 바닥글 링크가 실제로 열린다 (전에는 눌러도 반응 없음)
  await scrollShot(tester, '07b_home_footer', by: 1400);
  expect(await tapText(tester, '이용약관', contains: false), isTrue);
  expect(find.textContaining('제1조 (목적)'), findsOneWidget);
  await back(tester);
  expect(await tapText(tester, '자주 묻는 질문', contains: false), isTrue);
  expect(find.text('역매칭 서비스가 뭐예요?'), findsOneWidget);
  await back(tester);

  // 알림 → 이동
  await scrollToTop(tester);
  if (await tapIcon(tester, Icons.notifications_none_rounded) || await tapIcon(tester, Icons.notifications_rounded)) {
    await shot(tester, '08_notifications');
    expect(find.text('제안·견적'), findsOneWidget);
    if (await tapText(tester, '새로운 제안이 도착했어요')) {
      await shot(tester, '09_notif_to_post');
      // 제안 도착 알림은 데모 계정 본인의 요청으로 이동한다
      expect(find.text('경영학과 MT 30명 펜션 찾아요'), findsWidgets);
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
  // 목록에서 방마다 제안 금액이 보인다 (어느 사장님이 얼마였는지 방에 들어가지 않아도)
  expect(find.text('제안 ₩950,000'), findsOneWidget);
  // 실서버처럼 제안을 보낸 사장님마다 방이 있다 (빈 채팅 화면은 qa_chat_empty_test)
  expect(find.text('대청호스테이'), findsOneWidget);
  expect(find.text('의림지황토'), findsOneWidget);
  expect(await tapText(tester, '대청호스테이'), isTrue);
  await shot(tester, '15b_chat_room_pending_quote');
  expect(await tapText(tester, '확인', contains: false), isTrue); // "제안서가 도착했어요" 배너
  await shot(tester, '15c_chat_quote_card');
  expect(find.textContaining('950,000'), findsWidgets); // 수락 전 제안 금액
  await back(tester);
  if (find.text('메시지를 입력하세요').evaluate().isNotEmpty) await back(tester);

  await tab(tester, '마이');
  await shot(tester, '16_my');
  await scrollShot(tester, '17_my_scrolled');

  for (final (menu, name) in [('예약 내역', '18_reservations'), ('찜 목록', '19_wishlist'), ('내 요청', '20_my_quotes'), ('받은 예약 요청', '23_host_reservations'), ('내가 보낸 견적', '24_host_quotes')]) {
    await tab(tester, '마이');
    await scrollToTop(tester);
    if (await tapText(tester, menu)) {
      await shot(tester, name);
      await back(tester);
    }
  }

  // 빈 예약 내역의 버튼이 탐색 탭으로 보낸다
  await tab(tester, '마이');
  await scrollToTop(tester);
  expect(await tapText(tester, '예약 내역'), isTrue);
  expect(await tapText(tester, '서비스 둘러보기 →'), isTrue);
  expect(find.byType(SearchPage), findsOneWidget); // 가려진 탭(Offstage)은 찾지 않으므로 탐색 탭이 보일 때만 통과

  // 내 서비스 관리 → 서비스 제목 눌러 상세(호스트 보기)
  await tab(tester, '마이');
  if (await tapText(tester, '내 서비스 관리')) {
    await shot(tester, '22_host_services');
    if (await tapText(tester, '청주 숲속 독채 펜션')) {
      await shot(tester, '25_host_service_detail');
      expect(find.byTooltip('찜하기'), findsNothing); // 내 서비스는 찜하지 않는다
      expect(find.byTooltip('찜 해제'), findsNothing);
      expect(find.byTooltip('공유'), findsOneWidget);
      await back(tester);
    }
    await back(tester);
  }

  // 설정(톱니) → 알림 설정. 키워드 알림은 사장님 알림이라 손님 모드엔 없다(Q311) → 사장님 메뉴 "새 요청 알림 키워드"로
  await tab(tester, '마이');
  await scrollToTop(tester);
  if (await tapIcon(tester, Icons.settings_outlined) && await tapText(tester, '알림 설정')) {
    await shot(tester, '21_alarm_settings');
    expect(find.text('키워드 알림'), findsNothing);
    await back(tester);
  }
  await tab(tester, '마이');
  await scrollToTop(tester);
  if (await tapText(tester, '새 요청 알림 키워드')) {
    await settle(tester);
    await expectAboveKeyboard(tester, '추가', '21a_alarm_keyboard', focus: find.byType(TextField).first); // 키워드는 추가 즉시 저장 — 입력 중 필요한 버튼은 옆의 추가
    await tester.enterText(find.byType(TextField).first, '워크숍');
    await tapText(tester, '추가', contains: false);
    await shot(tester, '21b_alarm_keyword_added');
  }
}

void main() {
  setUpAll(loadQaFonts);

  for (final device in [qaPhone, qaSmall, qaLargeText]) {
    testWidgets('QA 투어 (${device.name})', (tester) async {
      setUpQaView(tester, device: device);
      await runTour(tester);
      writeQaReport();
    });
  }
}
