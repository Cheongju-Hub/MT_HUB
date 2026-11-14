// 전시 시연 계정은 이름·비밀번호를 못 바꾼다 (Mock 모드)
// 에뮬레이터 전시 APK 점검(11/15): demo-guest-1 마이에 "비밀번호 변경"이 열려 있었다 — 관람객 한 명이 바꾸면
// 로그인 화면 "시연 계정" 버튼(정해진 비밀번호)이 다음 관람객부터 전부 실패한다
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/user_session.dart';

import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('시연 계정은 비밀번호 변경·회원정보 수정 대신 안내가 뜬다', (tester) async {
    setUpQaView(tester, folder: 'demo_account_lock');
    await startLoggedIn(tester);
    UserSession.instance.email = 'demo-guest-1@spacehub.test';
    await tab(tester, '마이');
    expect(await scrollToText(tester, '비밀번호 변경'), isTrue);
    expect(await tapText(tester, '비밀번호 변경'), isTrue); // 누른 뒤 2초 안(안내가 떠 있는 동안)에 확인
    expect(findTextLoose('시연 계정은 이름·비밀번호를 바꿀 수 없어요'), findsOneWidget);
    expect(find.text('현재 비밀번호'), findsNothing);
    await tester.tap(find.text('회원정보 수정'));
    await tester.pump(const Duration(milliseconds: 300));
    await shot(tester, '01_blocked');
    expect(find.text('회원정보 수정'), findsOneWidget); // 하위 화면 머리글이 하나 더 생기지 않음

    // 일반 계정은 그대로 열린다
    UserSession.instance.email = 'someone@example.com';
    await settle(tester, const Duration(seconds: 3)); // 안내가 사라질 때까지
    expect(await tapText(tester, '비밀번호 변경'), isTrue);
    await settle(tester);
    expect(find.text('현재 비밀번호'), findsOneWidget);
    writeQaReport();
  });
}
