// QA 흐름 테스트 — 실제 사용자가 하는 일을 끝까지 따라가며 캡처한다 (Mock 모드 전용)
// flutter test test/qa --dart-define=MOCK_MODE=true
// 결과: build/qa/flow_*/*.png, errors.txt
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:space_hub/core/korean_text.dart';
import 'package:space_hub/main.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/models/reverse_data.dart';
import 'package:space_hub/widgets/quote_sheet.dart';

import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('흐름: 이메일 로그인·가입 화면', (tester) async {
    setUpQaView(tester, folder: 'flow_login');
    SharedPreferences.setMockInitialValues({'hasSeenOnboarding': true});
    await tester.pumpWidget(RepaintBoundary(key: qaRootKey, child: const SpaceHubApp()));
    await settle(tester);
    await skipOnboarding(tester);
    if (await tapText(tester, '이메일로 로그인')) {
      await shot(tester, '01_email_login');
      await expectAboveKeyboard(tester, '로그인', '01b_email_login_keyboard');
      // 빈 칸으로 로그인 시도 → 안내가 나와야 한다
      await tapText(tester, '로그인', contains: false, last: true);
      await shot(tester, '02_email_login_empty_submit');
      await back(tester);
    }
    if (await tapText(tester, '이메일로 가입')) {
      await shot(tester, '03_signup');
      await scrollShot(tester, '04_signup_scrolled');
      await back(tester);
    }
    writeQaReport();
  });

  testWidgets('흐름: 조건 올리기(요청서 작성)', (tester) async {
    setUpQaView(tester, folder: 'flow_request');
    await startLoggedIn(tester);
    await openRequestForm(tester, '펜션', sheetShot: '01_category_sheet');
    await shot(tester, '02_needs_form');
    await scrollShot(tester, '03_needs_form_scrolled');
    await scrollShot(tester, '04_needs_form_bottom', by: 1400);
    await expectAboveKeyboard(tester, '사장님들께 제안 요청하기', '04b_needs_form_keyboard', focus: find.byType(TextField).last);
    // 아무것도 안 채우고 제출 → 무엇이 빠졌는지 알려줘야 한다
    await tapText(tester, '사장님들께 제안 요청하기');
    await shot(tester, '05_needs_form_empty_submit');
    expect(find.text('날짜를 선택해주세요'), findsOneWidget); // 빠진 날짜 칸으로 스크롤돼 화면에 보인다
    writeQaReport();
  });

  // 펜션 말고 다른 카테고리 요청서도 화면으로 확인한다 (항목·단위·평균 시세가 카테고리마다 다르다)
  // 같은 테스트 안에서 앱을 다시 띄우면 로그인·화면이 남으므로 카테고리마다 따로 돈다
  for (final cat in const ['식당', '전세버스', '워크숍', '파티룸']) {
    testWidgets('흐름: $cat 요청서', (tester) async {
      setUpQaView(tester, folder: 'flow_request_$cat');
      await startLoggedIn(tester);
      await openRequestForm(tester, cat);
      expect(find.text('사장님들께 제안 요청하기'), findsOneWidget, reason: '$cat 요청서가 열려야 한다');
      expect(find.text(cat), findsWidgets);
      // 기본 예산은 평균 시세와 비슷하게 잡혀 있어 처음부터 "제안이 적을 수 있어요" 경고가 뜨지 않는다
      expect(findTextLoose('제안이 적을 수 있어요'), findsNothing, reason: '$cat 기본 예산');
      await shot(tester, '01_top');
      await scrollShot(tester, '02_mid');
      await scrollShot(tester, '03_bottom', by: 1400);
      writeQaReport();
    });
  }

  // 출발지를 쓰고 키보드 "다음"을 누르면 도착지로 넘어간다 (전에는 키보드만 닫혀 다시 눌러야 했다)
  testWidgets('흐름: 전세버스 요청서 출발지 → 도착지 다음 칸', (tester) async {
    setUpQaView(tester, folder: 'flow_request_next');
    await startLoggedIn(tester);
    await openRequestForm(tester, '전세버스');
    final fields = find.byType(TextField);
    await tester.tap(fields.at(0));
    await tester.enterText(fields.at(0), '충북대 정문');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await settle(tester);
    expect(tester.widget<TextField>(fields.at(1)).focusNode!.hasFocus, isTrue);
    writeQaReport();
  });

  // 견적 금액을 쓰고 키보드 "다음"을 누르면 사이의 예산 칩(포커스 대상)을 건너뛰고 설명 칸으로 간다
  testWidgets('흐름: 견적 시트 금액 → 설명 다음 칸', (tester) async {
    setUpQaView(tester, folder: 'flow_quote_next');
    await startLoggedIn(tester);
    final post = kPosts.firstWhere((p) => parseWon(p.budget) > 0);
    showQuoteSheet(tester.element(find.text('홈').last), postId: post.id); // 보이는 하단 탭의 context로 연다
    await settle(tester);
    expect(find.text('예산 그대로'), findsOneWidget); // 칩이 사이에 있는 경우를 확인한다
    final fields = find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField));
    await tester.tap(fields.at(0));
    await tester.enterText(fields.at(0), '300000');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await settle(tester);
    await shot(tester, '01_description_focused');
    expect(tester.widget<TextField>(fields.at(1)).focusNode!.hasFocus, isTrue);
    // 키보드(300dp)가 올라와도 제출 버튼은 키보드 위에 다 보이고, 시트가 넘치지 않는다 (리뷰 시트에서 버튼이 반쯤 가렸던 것과 같은 검사)
    const keyboard = 300.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboard * 3);
    await settle(tester);
    await shot(tester, '02_keyboard');
    expect(qaErrors.where((e) => e.contains('overflowed')), isEmpty);
    final visibleBottom = (tester.view.physicalSize.height - keyboard * 3) / tester.view.devicePixelRatio;
    final submit = find.ancestor(of: find.text('제출하기'), matching: find.byType(ElevatedButton));
    expect(tester.getRect(submit).bottom, lessThanOrEqualTo(visibleBottom));
    tester.view.resetViewInsets();
    await settle(tester);
    writeQaReport();
  });

  // 데모 계정은 손님이면서 사장님(서비스 2개, 내 요청 있음). 전에는 한 홈에 손님 일과 사장님 현황이 섞였다 →
  // 손님/사장님 모드로 나눈다(배달 앱의 손님 앱·사장님 앱처럼). 요청도 올리는 겸용 계정은 손님 모드로 시작
  testWidgets('홈: 손님 모드 ⇄ 사장님 모드 — 서로 다른 홈과 탭', (tester) async {
    setUpQaView(tester, folder: 'home_mixed_role');
    await startLoggedIn(tester);
    await settle(tester);
    // 손님 모드: 손님 일만 — 사장님 현황 없음, AI픽 탭 있음
    expect(findTextLoose('가 도착했어요'), findsOneWidget);
    expect(find.text('사장님 현황', skipOffstage: false), findsNothing);
    expect(find.text('AI픽'), findsOneWidget);
    await shot(tester, '01_guest_mode');
    // 사장님 모드: 사장님 일만 — 손님용 카테고리·검색 없음, 두 번째 탭은 요청 보드, AI픽 없음
    await switchMode(tester, toHost: true);
    await settle(tester);
    await shot(tester, '02_host_mode');
    expect(find.text('사장님 현황'), findsOneWidget);
    expect(find.text('사장님 메뉴', skipOffstage: false), findsWidgets);
    expect(find.text('무엇을 제안받을까요?', skipOffstage: false), findsNothing);
    expect(find.text('AI픽'), findsNothing);
    expect(find.text('요청 보드'), findsOneWidget);
    await tapText(tester, '받은 예약', contains: false);
    await shot(tester, '03_host_menu_reservations');
    expect(find.text('받은 예약 요청', skipOffstage: false).evaluate().isNotEmpty || find.textContaining('예약').evaluate().isNotEmpty, isTrue);
    await tab(tester, '홈');
    // 다시 손님 모드
    await switchMode(tester, toHost: false);
    await settle(tester);
    expect(find.text('사장님 현황', skipOffstage: false), findsNothing);
    expect(find.text('AI픽'), findsOneWidget);
    writeQaReport();
  });

  testWidgets('흐름: 카테고리 둘러보기', (tester) async {
    setUpQaView(tester, folder: 'flow_category');
    await startLoggedIn(tester);
    await tapText(tester, '식당', contains: false); // 넓은 웹에서는 왼쪽 소개 글("펜션·식당·…")에도 들어 있어 정확히 찾는다
    await shot(tester, '01_category_restaurant');
    // 인원은 −/+로 한 명씩 정확히 맞출 수 있다 (슬라이더만으로는 31명 같은 값을 맞추기 어려웠다)
    final plus = find.byWidgetPredicate((w) => w is Semantics && w.properties.label == '인원 늘리기', skipOffstage: false);
    await tester.ensureVisible(plus);
    await settle(tester);
    await tester.tap(plus);
    await settle(tester);
    expect(find.text('31명'), findsOneWidget);
    await shot(tester, '01b_people_plus');
    await scrollShot(tester, '02_category_scrolled');
    // 기본 예산(1인 3만원)은 평균 시세(약 3.9만원)와 비슷해 경고가 없고, 1만원으로 내리면 제안이 적을 수 있다고 알린다
    const lowBudget = '예산이 평균 시세보다 많이 낮아 제안이 적을 수 있어요';
    expect(findTextLoose(lowBudget), findsNothing);
    // 큰 글씨에서는 예산 칸이 아직 아래라 만들어지지 않았다 — 예산 제목이 보일 때까지 내린다
    await tester.scrollUntilVisible(find.text('예산'), 120, scrollable: find.byType(Scrollable).first);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -120), warnIfMissed: false);
    await settle(tester);
    final budget = find.byType(Slider).last;
    await tester.ensureVisible(budget);
    await settle(tester);
    await tester.drag(budget, const Offset(-600, 0));
    await settle(tester);
    await shot(tester, '03_low_budget');
    expect(findTextLoose(lowBudget), findsOneWidget);
    writeQaReport();
  });

  // 서버가 자기 서비스 예약을 막지 않으므로, 탐색에서 내 서비스를 열면 예약·찜 버튼이 없어야 한다
  testWidgets('흐름: 탐색에서 내 서비스를 열면 사장님 보기', (tester) async {
    final semantics = tester.ensureSemantics();
    setUpQaView(tester, folder: 'flow_own_service');
    await startLoggedIn(tester); // 데모 계정은 청주 숲속 독채 펜션의 사장님
    await tab(tester, '탐색');
    // 목록 카드에도 내 서비스에는 찜 하트가 없다 (상세의 사장님 보기와 같게)
    // 하트는 카드 구석에 겹쳐 그리므로 카드를 감싼 가장 가까운 Stack 안에서 찾는다
    final ownCard = find.ancestor(of: find.text(keepWords('청주 숲속 독채 펜션')), matching: find.byType(Stack)).first; // 카드 제목은 단어 단위 줄바꿈
    expect(find.descendant(of: ownCard, matching: find.bySemanticsLabel(RegExp('찜'))), findsNothing);
    expect(find.bySemanticsLabel('찜하기'), findsWidgets); // 다른 서비스에는 있다
    // 하트 터치 영역은 48×48 (전에는 36×20이라 빗나가면 카드가 열렸다)
    final heartArea = find.ancestor(of: find.byIcon(Icons.favorite_border_rounded).first, matching: find.byType(SizedBox)).first;
    expect(tester.getSize(heartArea), const Size(48, 48));
    expect(await tapText(tester, '청주 숲속 독채 펜션'), isTrue);
    await shot(tester, '01_own_service');
    expect(find.text('예약하기'), findsNothing);
    expect(find.byTooltip('찜하기'), findsNothing);
    expect(find.byTooltip('찜 해제'), findsNothing);
    writeQaReport();
    semantics.dispose();
  });

  testWidgets('흐름: 서비스 바로 예약 → 결제', (tester) async {
    setUpQaView(tester, folder: 'flow_booking');
    await startLoggedIn(tester);
    await tab(tester, '탐색');
    await tapText(tester, '대청호 호수뷰 단체펜션');
    await shot(tester, '01_service_detail');
    if (await tapText(tester, '예약하기', contains: false)) {
      await shot(tester, '02_booking_sheet');
      // 날짜 없이 누르면 시트 안에 바로 안내 (전에는 스낵바가 시트 뒤에 떠서 아무 반응이 없어 보였다)
      await tapText(tester, '예약하고 결제하기');
      await settle(tester);
      await shot(tester, '02a_no_date');
      expect(find.text('예약 일정을 먼저 선택해주세요'), findsOneWidget);
      await tapText(tester, '날짜를 선택해주세요');
      await shot(tester, '02b_date_picker');
      await pickOvernightRange(tester);
      await shot(tester, '02c_date_range');
      await tapText(tester, '저장');
      await shot(tester, '02d_booking_with_dates');
      await tapText(tester, '예약하고 결제하기');
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '03_checkout');
      await tapText(tester, '카카오페이');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -900), warnIfMissed: false);
      await shot(tester, '04_checkout_scrolled');
      await tapText(tester, '주문 내용을 확인했으며');
      await shot(tester, '04b_checkout_agreed');
      await tapText(tester, '결제하기', last: true);
      await settle(tester, const Duration(seconds: 3));
      await shot(tester, '05_after_pay');
    }
    writeQaReport();
  });

  // 처음 쓰는 사람도 긴 글을 치지 않고 바로 해 보게 — 예시 문장 채우기 → 청주 펜션들이 나온다
  testWidgets('흐름: AI 픽 예시 문장으로 해보기', (tester) async {
    setUpQaView(tester, folder: 'flow_aipick_example');
    await startLoggedIn(tester);
    await tab(tester, 'AI픽');
    expect(await tapText(tester, '예시 문장으로 해보기'), isTrue);
    await settle(tester);
    await shot(tester, '01_example_filled');
    final filled = tester.widget<TextField>(find.byType(TextField).first).controller!.text;
    expect(filled, contains('청주 근처로 찾고 있어요')); // 예시 문장이 채워진다
    expect(filled, isNot(startsWith('예)')));
    expect(find.text('예시 문장으로 해보기'), findsNothing); // 채운 뒤에는 사라진다
    await tester.tap(find.text('AI 매칭 시작하기'));
    // 찾는 동안 AI가 하는 일을 단계로 보여 주고, 첫 단계에 문장에서 읽어 낸 조건을 칩으로 보인다
    await settle(tester, const Duration(milliseconds: 1000));
    await shot(tester, '01b_example_searching');
    expect(find.text('문장에서 조건을 읽었어요'), findsOneWidget);
    expect(find.text('20명'), findsOneWidget);
    await settle(tester, const Duration(seconds: 4));
    await shot(tester, '02_example_result');
    expect(find.textContaining('개의 서비스를'), findsOneWidget); // "찾았어요!"엔 줄바꿈 방지 문자가 들어 있다
    writeQaReport();
  });

  // 결과를 보고 돌아와 다른 문장으로 다시 — 긴 글을 자판으로 지우지 않고 "지우고 다시 쓰기", 예시는 누를 때마다 다른 종류
  testWidgets('흐름: AI 픽 지우고 다른 예시로 다시', (tester) async {
    setUpQaView(tester, folder: 'flow_aipick_again');
    await startLoggedIn(tester);
    await tab(tester, 'AI픽');
    String text() => tester.widget<TextField>(find.byType(TextField).first).controller!.text;
    expect(find.text('지우고 다시 쓰기'), findsNothing); // 처음 화면은 팀원 시안 그대로
    await tapText(tester, '예시 문장으로 해보기');
    await settle(tester);
    expect(text(), contains('1박'));
    await shot(tester, '01_filled_with_clear');
    expect(await tapText(tester, '지우고 다시 쓰기'), isTrue);
    await settle(tester);
    expect(text(), isEmpty);
    await tapText(tester, '예시 문장으로 해보기');
    await settle(tester);
    expect(text(), contains('회식'));
    await shot(tester, '02_second_example');
    await tester.tap(find.text('AI 매칭 시작하기'));
    await settle(tester, const Duration(seconds: 5));
    await shot(tester, '03_food_result');
    expect(find.text('청주 한우 단체연회장'), findsOneWidget);
    await tapText(tester, '나중에 보낼게요');
    await settle(tester);
    await tapText(tester, '지우고 다시 쓰기');
    await tapText(tester, '예시 문장으로 해보기');
    await settle(tester);
    expect(text(), contains('종강 파티'));
    await tester.tap(find.text('AI 매칭 시작하기'));
    await settle(tester, const Duration(seconds: 5));
    await shot(tester, '04_party_result');
    expect(find.text('충대 앞 루프탑 파티룸'), findsOneWidget);
    writeQaReport();
  });

  testWidgets('흐름: AI 픽 입력 → 결과 → 사장님 알림', (tester) async {
    setUpQaView(tester, folder: 'flow_aipick');
    await startLoggedIn(tester);
    await tab(tester, 'AI픽');
    await typeInto(tester, '11월 20일~21일 1박, 가평에서 20명. 1인당 3~5만원, 바비큐랑 주차 되는 곳');
    await shot(tester, '01_aipick_filled');
    await expectAboveKeyboard(tester, 'AI 매칭 시작하기', '01b_aipick_keyboard');
    await tapText(tester, 'AI 매칭 시작하기');
    await settle(tester, const Duration(seconds: 4));
    await shot(tester, '02_aipick_result');
    await scrollShot(tester, '03_aipick_result_scrolled');
    if (await tapText(tester, '알림 보내기')) {
      await settle(tester, const Duration(seconds: 11)); // Mock 알림(4초)과 배너(5초) 타이머가 끝나길 기다린다
      await shot(tester, '04_aipick_sent');
      // AI 픽에서 말한 조건이 요청서에 미리 채워져, 같은 걸 다시 입력하지 않는다
      expect(await tapText(tester, '요청도 올려서 제안 더 받기'), isTrue);
      await settle(tester, const Duration(seconds: 2));
      await shot(tester, '05_request_prefilled');
      expect(find.text('사장님들께 제안 요청하기'), findsOneWidget);
      // 인원 — 작은 폰·큰 글씨에서는 아래 바(내 예산·시세·버튼)가 커서 인원 칸이 첫 화면 밖이라 먼저 내린다
      await tester.scrollUntilVisible(find.text('20명'), 200,
          scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable().first);
      expect(find.text('20명'), findsWidgets);
      // 작은 폰·큰 글씨에서는 지역 칸이 아직 안 그려진 아래쪽이라 먼저 내린다
      await tester.scrollUntilVisible(find.text('경기'), 200,
          scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable().first);
      expect(tester.widget<Text>(find.text('경기')).style?.color, Colors.white); // "가평에서" → 지역 경기가 골라져 있다
      await scrollShot(tester, '06_request_prefilled_bottom', by: 900);
      expect(find.textContaining('바비큐랑 주차 되는 곳'), findsOneWidget); // 원문이 "추가로 전할 말"로 넘어온다
    }
    writeQaReport();
  });

  testWidgets('흐름: 요청 보드 → 요청글 상세', (tester) async {
    setUpQaView(tester, folder: 'flow_board');
    await startLoggedIn(tester);
    await tab(tester, '탐색');
    await tapText(tester, '요청 보드');
    await shot(tester, '01_board'); // 내 요청이 있으면 내 요청 탭부터 열린다
    await tapText(tester, '다른 요청');
    await scrollShot(tester, '02_board_scrolled');
    await scrollToTop(tester);
    if (await tapText(tester, '단체 숙소 및 바비큐 제안 요청')) {
      await shot(tester, '03_post_detail');
      expect(find.byTooltip('뒤로'), findsWidgets); // 아이콘만 있는 뒤로 버튼도 화면 읽기에서 이름이 있다
      await scrollShot(tester, '04_post_detail_bids', by: 900);
      // 사장님이 금액을 정할 때 다른 사장님 견적의 최저가도 보인다 (상세에서 이미 보이는 정보)
      // 손님 모드에서는 견적 버튼이 없고 사장님 모드로 가는 길만 있다 (Q312) → 바꾸면 같은 화면에서 견적 버튼
      expect(find.text('이 요청에 견적 보내기'), findsNothing);
      expect(await tapText(tester, '사장님 모드로', contains: false), isTrue);
      await settle(tester);
      expect(await tapText(tester, '이 요청에 견적 보내기'), isTrue);
      await settle(tester);
      await shot(tester, '05_quote_sheet_lowest');
      expect(find.text('다른 사장님 견적 2개 · 지금 최저 ₩1,200,000'), findsOneWidget);
      // 입력한 금액이 지금 최저보다 비싼지 싼지 바로 보인다 (예산보다 낮아도 최저보다 비쌀 수 있다)
      final price = find.byType(TextField).first;
      await tester.enterText(price, '1300000');
      await settle(tester);
      await shot(tester, '06_quote_above_lowest');
      expect(findTextLoose('지금 최저(₩1,200,000)보다 ₩100,000 높아요'), findsOneWidget);
      await tester.enterText(price, '1100000');
      await settle(tester);
      expect(findTextLoose('지금 최저보다 ₩100,000 낮아요'), findsOneWidget);
      expect(findTextLoose('0 개수를 다시 확인'), findsNothing);
      // 0을 하나 빠뜨리면(150만원 예산에 13만원) "가장 싼 제안" 칭찬 대신 자릿수를 확인하라고 한다
      await tester.enterText(price, '130000');
      await settle(tester);
      await shot(tester, '06b_quote_typo');
      expect(findTextLoose('예산의 9%예요 · 금액의 0 개수를 다시 확인해 주세요'), findsOneWidget);
      expect(findTextLoose('가장 싼 견적이 돼요'), findsNothing);
      // 빠른 금액 칩: 예산 칩만 있으면 최저보다 비싼 금액만 고를 수 있다 → 최저 기준 칩 (120만 × 0.95 = 114만)
      await tester.ensureVisible(find.text('최저보다 5% 낮게')); // 작은 폰·큰 글씨에서는 칩 줄이 시트 안에서 스크롤해야 보인다
      await settle(tester);
      await tester.tap(find.text('최저보다 5% 낮게'));
      await settle(tester);
      expect(tester.widget<TextField>(price).controller!.text, '1,140,000');
      expect(findTextLoose('가장 싼 견적이 돼요'), findsOneWidget);
      await back(tester);
    }
    writeQaReport();
  });

  testWidgets('흐름: 마이 — 프로필·비밀번호·사장님 등록·로그아웃', (tester) async {
    setUpQaView(tester, folder: 'flow_my');
    await startLoggedIn(tester);
    await tab(tester, '마이');
    if (await tapText(tester, '프로필 수정')) {
      await shot(tester, '01_edit_profile');
      await expectAboveKeyboard(tester, '저장하기', '01b_edit_profile_keyboard', focus: find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField)).last);
      await back(tester);
    }
    // 설정 시트 (비밀번호 변경은 마이 메뉴로 옮겨 qa_account_flow_test에서 확인)
    if (await tapIcon(tester, Icons.settings_outlined)) {
      await shot(tester, '02_settings');
      // 시트 바깥을 눌러 닫기 — 웹에서는 앱이 가운데 폰 폭이라 화면 구석이 아니라 앱 영역 구석
      await tester.tapAt(tester.getTopLeft(find.byType(Navigator).first) + const Offset(10, 10));
      await settle(tester);
    }
    await tab(tester, '마이');
    if (await tapText(tester, '내 서비스 관리')) {
      if (await tapText(tester, '새 서비스')) {
        await shot(tester, '04_new_service_form');
        await expectAboveKeyboard(tester, '등록하기', '04b_new_service_keyboard', focus: find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField)).last);
        await back(tester);
      }
      if (await tapText(tester, '옵션 추가')) {
        await shot(tester, '05_new_option_form');
        await expectAboveKeyboard(tester, '추가하기', '05b_new_option_keyboard', focus: find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField)).last);
        await back(tester);
      }
      await back(tester);
    }
    await tab(tester, '마이');
    await scrollShot(tester, '06_my_bottom', by: 2000);
    if (await tapText(tester, '로그아웃')) {
      await shot(tester, '07_logout_confirm');
      await tapText(tester, '로그아웃', last: true);
      await settle(tester, const Duration(seconds: 11)); // Mock 알림(4초)과 배너(5초) 타이머가 끝나길 기다린다
      await shot(tester, '08_after_logout');
    }
    writeQaReport();
  });
}
