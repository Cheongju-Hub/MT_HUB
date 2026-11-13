// 처음 가입한 손님의 첫 화면 (Mock 모드)
// 데모 계정과 섞이지 않고, 빈 상태에서 무엇을 해야 할지 보이는지 확인한다.
// 결과: build/qa/new_user/*.png, errors.txt
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/core/korean_text.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:space_hub/main.dart';

import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('새 손님: 가입 → 홈 → 마이가 데모 계정과 섞이지 않는다', (tester) async {
    setUpQaView(tester, folder: 'new_user');
    SharedPreferences.setMockInitialValues({'hasSeenOnboarding': true});
    await tester.pumpWidget(RepaintBoundary(key: qaRootKey, child: const SpaceHubApp()));
    await settle(tester);
    await skipOnboarding(tester);

    expect(await tapText(tester, '이메일로 가입하고 시작하기'), isTrue);
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, '김새봄');
    await settle(tester);
    await tapText(tester, '다음', contains: false, last: true);
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'newbie@test.com');
    await settle(tester);
    await tapText(tester, '다음', contains: false, last: true);
    await settle(tester);
    await tester.enterText(find.byType(TextField).at(0), 'password123');
    await tester.enterText(find.byType(TextField).at(1), 'password123');
    await settle(tester);
    await tapText(tester, '다음', contains: false, last: true);
    await settle(tester);
    await tapText(tester, '전체 동의하기');
    await settle(tester);
    await tapText(tester, '가입하고 시작하기');
    await settle(tester, const Duration(seconds: 3));
    await tapText(tester, 'SPACE HUB 시작하기');
    await settle(tester, const Duration(seconds: 3));

    await shot(tester, '01_home');
    expect(find.text('사장님 현황'), findsNothing); // 서비스가 없는 새 손님은 사장님이 아니다
    expect(find.text('경영학과 MT 30명 펜션 찾아요'), findsNothing); // 데모 계정의 요청이 내 것으로 보이면 안 된다
    await scrollShot(tester, '02_home_scrolled');

    await tab(tester, '채팅');
    await shot(tester, '03_chat');
    expect(find.text('아직 채팅이 없어요'), findsOneWidget);

    await tab(tester, '마이');
    await shot(tester, '04_my');
    expect(find.text('김새봄'), findsWidgets);
    expect(find.text('손님'), findsWidgets); // 이름 옆 배지
    // 서비스가 없으면 빈 사장님 화면 대신 사장님이 되는 입구 하나
    expect(find.text('서비스 등록하고 사장님 시작하기'), findsOneWidget);
    expect(find.text('받은 예약 요청'), findsNothing);
    expect(find.text('0개'), findsNWidgets(2)); // 찜 0개, 작성 리뷰 0개 — 데모 계정의 찜이 섞이지 않는다

    // ── 사장님 시작: 서비스 등록 → 다음 할 일 안내 → 맞는 손님 요청 ──
    expect(await tapText(tester, '서비스 등록하고 사장님 시작하기'), isTrue);
    await settle(tester);
    await shot(tester, '05_host_empty');
    expect(find.textContaining(keepWords('견적을 보낼 수 있고')), findsOneWidget); // 안내는 단어 단위 줄바꿈(keepWords)으로 그려진다
    expect(await tapText(tester, '서비스 등록하기'), isTrue);
    await settle(tester);
    final fields = find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField));
    await tester.enterText(fields.at(0), '새봄 펜션');
    await tester.enterText(fields.at(1), '충북 청주');
    await tester.enterText(fields.at(2), '단체 손님 환영해요');
    await settle(tester);
    await tapText(tester, '등록하기', contains: false, last: true);
    await settle(tester, const Duration(seconds: 2));
    await shot(tester, '06_next_steps');
    expect(find.text('가격 옵션 추가하기'), findsOneWidget);
    expect(find.text(keepWords('새봄 펜션')), findsWidgets); // 새 계정의 내 서비스 목록에 잡힌다
    expect(find.textContaining('가격 옵션이 없어'), findsOneWidget); // 옵션이 왜 필요한지 카드에서 알려 준다
    expect(await tapText(tester, '맞는 손님 요청 보기'), isTrue);
    await settle(tester, const Duration(seconds: 2));
    await shot(tester, '07_host_board');
    expect(find.text('전체 보기'), findsOneWidget); // 내 서비스(펜션)에 맞는 요청 모아 보기
    writeQaReport();
  });

  // Mock에서도 실서버처럼 제안이 오면 그 사장님과의 채팅방이 생긴다 (전에는 제안만 오고 채팅은 비어 있었다)
  testWidgets('새 손님: 첫 요청 → 제안 3개 → 채팅방 3개', (tester) async {
    setUpQaView(tester, folder: 'new_user_request');
    SharedPreferences.setMockInitialValues({'hasSeenOnboarding': true});
    await tester.pumpWidget(RepaintBoundary(key: qaRootKey, child: const SpaceHubApp()));
    await settle(tester);
    await skipOnboarding(tester);
    expect(await tapText(tester, '이메일로 가입하고 시작하기'), isTrue);
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, '이첫봄');
    await settle(tester);
    await shot(tester, 's1_name');
    await tapText(tester, '다음', contains: false, last: true);
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'first@test.com');
    await settle(tester);
    await shot(tester, 's2_email');
    await tapText(tester, '다음', contains: false, last: true);
    await settle(tester);
    await tester.enterText(find.byType(TextField).at(0), 'password123');
    await tester.enterText(find.byType(TextField).at(1), 'password123');
    await settle(tester);
    await tapText(tester, '다음', contains: false, last: true);
    await settle(tester);
    await shot(tester, 's4_terms');
    await tapText(tester, '전체 동의하기');
    await tapText(tester, '가입하고 시작하기');
    await settle(tester, const Duration(seconds: 3));
    await shot(tester, 's5_welcome');
    await tapText(tester, 'SPACE HUB 시작하기');
    await settle(tester, const Duration(seconds: 3));
    await shot(tester, 's6_first_home');

    // 홈의 카테고리에서 펜션 요청서
    await tapText(tester, '펜션', contains: false);
    await settle(tester);
    await shot(tester, 'r1_form');
    await tapText(tester, '날짜를 선택해주세요');
    await settle(tester);
    await tester.tap(find.byTooltip('다음 달'));
    await settle(tester);
    await tester.tap(find.text('20').hitTestable().first); // 보이는 달의 20일 — "오늘+7일"과 겹치지 않는 날 (이용일 버그를 가려내려고)
    await settle(tester);
    await tapText(tester, '확인', contains: false, last: true);
    await settle(tester);
    await shot(tester, 'r3_before_submit');
    await tapText(tester, '사장님들께 제안 요청하기', last: true);
    // 요청을 올린 순간: 누구에게 알렸는지 보여 주는 축하 창 → 좋아요
    await settle(tester);
    await shot(tester, '00a_request_sent');
    expect(findTextLoose('요청이 올라갔어요!'), findsOneWidget);
    expect(findTextLoose('사장님 '), findsWidgets);
    await tapText(tester, '좋아요', contains: false);
    // 첫 제안(4초)이 오면 실서버처럼 위에서 "제안 도착" 배너가 내려온다 — 시연 2단계의 핵심 장면
    // (전에는 Mock 제안이 알림 목록에만 조용히 들어가 배너가 뜨지 않았다)
    await settle(tester, const Duration(seconds: 5));
    await shot(tester, '00_bid_banner');
    expect(find.textContaining('님이 제안을 보냈어요'), findsOneWidget);
    await settle(tester, const Duration(seconds: 13)); // Mock 자동 제안 3개(4·9·16초)
    await shot(tester, '01_after_bids');
    // 상세 머리의 이용일은 고른 일정의 첫날 — 전에는 "오늘+7일"이 나왔다
    expect(await tapText(tester, '제안 3개 비교하고 고르기'), isTrue);
    await settle(tester);
    await shot(tester, '01b_post_detail');
    final schedule = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? '').firstWhere((s) => RegExp(r'^\d{4}\.\d{2}\.\d{2} \(').hasMatch(s));
    final start = schedule.substring(0, 10);
    final weekLater = DateTime.now().add(const Duration(days: 7)).toString().substring(0, 10).replaceAll('-', '.');
    expect(start, isNot(weekLater));
    expect(find.textContaining('이용일 $start'), findsOneWidget);
    await back(tester);

    await tab(tester, '채팅');
    await settle(tester);
    await shot(tester, '02_chat_rooms');
    for (final host in ['대청호스테이', '속리산힐링', '의림지황토']) {
      expect(find.text(host), findsOneWidget, reason: '$host 제안 채팅방');
    }
    writeQaReport();
  });
}
