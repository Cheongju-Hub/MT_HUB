// 계정 흐름 — 회원정보 수정, 비밀번호 변경, 로그아웃 (Mock 모드 전용)
// flutter test test/qa/qa_account_flow_test.dart --dart-define=MOCK_MODE=true --timeout 60s
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/user_session.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/services/api_service.dart';

import 'qa_harness.dart';

/// 메뉴가 화면에 나타날 때까지 마이 화면을 손가락으로 밀어 내린다
Future<void> _scrollTo(WidgetTester tester, String label) async {
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  for (var i = 0; i < 15; i++) {
    final f = find.text(label).hitTestable();
    if (f.evaluate().isNotEmpty && tester.getCenter(f.first).dy < size.height - 120) return;
    await tester.dragFrom(Offset(size.width / 2, size.height * 0.6), const Offset(0, -150));
    await tester.pump(const Duration(milliseconds: 400));
  }
  fail('$label 메뉴까지 내려가지 못했어요');
}

/// 지금 키보드 포커스가 있는 입력칸의 순서 (없으면 -1)
int _focusedField(WidgetTester tester) => tester.widgetList<EditableText>(find.byType(EditableText)).toList().indexWhere((e) => e.focusNode.hasFocus);

void main() {
  setUpAll(loadQaFonts);

  testWidgets('비밀번호 변경 후 로그아웃하면 로그인 화면으로 돌아간다', (tester) async {
    setUpQaView(tester, folder: 'flow_account');
    await startLoggedIn(tester);
    await tab(tester, '마이');

    await _scrollTo(tester, '비밀번호 변경');
    await tapText(tester, '비밀번호 변경');
    await settle(tester);
    await shot(tester, '01_change_pw');
    await expectAboveKeyboard(tester, '변경하기', '01b_change_pw_keyboard');
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(3));
    // 키보드 "다음"으로 현재 → 새 비밀번호 칸으로 넘어간다
    await tester.tap(fields.at(0));
    await tester.enterText(fields.at(0), 'oldpass123');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await settle(tester);
    expect(_focusedField(tester), 1);
    await tester.enterText(fields.at(1), 'newpass123');
    await tester.enterText(fields.at(2), 'newpass123');
    await settle(tester);
    // 쓰는 중에 채팅 알림이 와서 화면 전체가 다시 그려져도 쓰던 글이 남는다 (전에는 build마다 입력칸을 새로 만들어 지워졌다)
    ApiService.incomingNotifs.add(const NotifItem(id: 'qa-live-1', type: 'chat', title: '새 메시지', body: '안녕하세요', time: '방금', isRead: false,
        kind: 'MESSAGE_RECEIVED', targetType: 'CHAT_ROOM', targetId: 'qa-room'));
    await settle(tester, const Duration(seconds: 6)); // 배너가 사라질 때까지
    expect(tester.widget<TextField>(fields.at(0)).controller!.text, 'oldpass123');
    expect(tester.widget<TextField>(fields.at(1)).controller!.text, 'newpass123');
    await shot(tester, '02_filled');
    await tapText(tester, '변경하기', last: true);
    await settle(tester);
    await shot(tester, '03_changed');
    expect(find.text('마이페이지'), findsOneWidget); // 저장 후 마이로 돌아온다
    expect(qaErrors, isEmpty);
    await settle(tester, const Duration(seconds: 3));

    await _scrollTo(tester, '로그아웃');
    await tapText(tester, '로그아웃');
    await settle(tester);
    await shot(tester, '04_logout_confirm');
    await tapText(tester, '로그아웃', last: true);
    await settle(tester, const Duration(seconds: 11));
    await shot(tester, '05_after_logout');
    expect(find.text('데모로 둘러보기'), findsOneWidget);
    expect(UserSession.instance.userId, isNull);
    writeQaReport();
  });

  testWidgets('회원정보 수정을 저장하면 마이로 돌아온다', (tester) async {
    setUpQaView(tester, folder: 'flow_account_profile');
    await startLoggedIn(tester);
    await tab(tester, '마이');
    await _scrollTo(tester, '회원정보 수정');
    await tapText(tester, '회원정보 수정');
    await settle(tester);
    await shot(tester, '01_edit');
    expect(find.text('회원 탈퇴'), findsNothing);
    // 이름 칸에서 키보드 "다음"을 누르면 읽기 전용 이메일을 건너뛰고 전화번호로 간다
    await tester.tap(find.byType(TextField).at(0));
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await settle(tester);
    expect(_focusedField(tester), 2);
    await _scrollTo(tester, '저장하기');
    await tapText(tester, '저장하기', contains: false);
    await settle(tester);
    await shot(tester, '02_saved');
    expect(find.text('마이페이지'), findsOneWidget);
    expect(qaErrors, isEmpty);
    await settle(tester, const Duration(seconds: 11));
    writeQaReport();
  });
}
