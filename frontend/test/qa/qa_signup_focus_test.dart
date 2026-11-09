// 회원가입 단계마다 입력칸에 바로 커서가 가는지 (Mock 모드)
// 11/8 에뮬레이터: 2단계부터 키보드가 닫혀 매번 입력칸을 다시 눌러야 했다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:space_hub/main.dart';

import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  bool focused(WidgetTester tester) => tester.widgetList<EditableText>(find.byType(EditableText)).any((e) => e.focusNode.hasFocus);

  testWidgets('가입: 키보드 "다음"으로 단계를 넘겨도 입력칸에 바로 쓸 수 있다', (tester) async {
    setUpQaView(tester, folder: 'signup_focus');
    SharedPreferences.setMockInitialValues({'hasSeenOnboarding': true});
    await tester.pumpWidget(RepaintBoundary(key: qaRootKey, child: const SpaceHubApp()));
    await settle(tester);
    await skipOnboarding(tester);
    expect(await tapText(tester, '이메일로 가입하고 시작하기'), isTrue);
    await settle(tester);

    // 단계마다 키보드가 올라온 채로 "다음" 버튼과 쓰는 칸이 보인다 (작은 폰·큰 글씨)
    await expectAboveKeyboard(tester, '다음', '00a_name_keyboard', focus: find.byType(TextField).first);
    await tester.enterText(find.byType(TextField).first, '김포커스');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await settle(tester);
    expect(find.textContaining('이메일을 알려주세요'), findsOneWidget);
    expect(focused(tester), isTrue, reason: '2단계 이메일 칸');
    await expectAboveKeyboard(tester, '다음', '00b_email_keyboard', focus: find.byType(TextField).first);

    await tester.enterText(find.byType(TextField).first, 'focus@test.com');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await settle(tester);
    await shot(tester, '01_password_step');
    expect(focused(tester), isTrue, reason: '3단계 비밀번호 칸');
    await expectAboveKeyboard(tester, '다음', '01b_password_keyboard', focus: find.byType(TextField).last);
    writeQaReport();
  });
}
