// 아이콘만 있는 버튼이 화면 읽기 프로그램(톡백·보이스오버)에서 이름으로 읽히는지 (Mock 모드)
// 전에는 홈의 알림 종·찜 하트·마이의 설정·채팅 보내기가 "버튼"으로만 읽혔다.
import 'package:flutter_test/flutter_test.dart';

import 'qa_harness.dart';

void main() {
  setUpAll(loadQaFonts);

  testWidgets('아이콘 버튼에 이름이 있다: 알림·찜·설정', (tester) async {
    final semantics = tester.ensureSemantics();
    setUpQaView(tester, folder: 'semantics');
    await startLoggedIn(tester);

    expect(find.bySemanticsLabel(RegExp(r'^알림')), findsWidgets); // 안 읽은 알림이 있으면 개수까지
    await scrollShot(tester, '01_home_scrolled', by: 900);
    expect(find.bySemanticsLabel(RegExp(r'찜하기|찜 해제')), findsWidgets);

    await tab(tester, '마이');
    expect(find.bySemanticsLabel('설정'), findsWidgets);
    writeQaReport();
    semantics.dispose();
  });
}
