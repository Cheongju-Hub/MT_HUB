// 처음 보는 테스터의 사용성 투어(11/14) 공용 도구 — 새로 가입해서 시작하고, 화면마다 스크린샷과 "보인 글자"를 errors.txt에 남긴다.
// 여정별 테스트: qa_firstuse_guest_test.dart(손님: 조건→제안 비교→수락→결제), qa_firstuse_later_test.dart(수락 뒤 나중에 결제),
// qa_firstuse_host_test.dart(사장님: 서비스 등록→요청 보드→먼저 제안). Mock 데이터가 프로세스 안에서 이어지므로 여정마다 파일을 나눴다
// flutter test test/qa/qa_firstuse_guest_test.dart --dart-define=MOCK_MODE=true
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:space_hub/main.dart';

import 'qa_harness.dart';

/// 지금 화면에 보이는 글자를 모아 둔다 — 스크린샷과 함께 "무엇이 보였나"를 기록
void dumpTexts(WidgetTester tester, String step) {
  final texts = <String>[];
  for (final e in find.byType(Text).hitTestable().evaluate()) {
    final w = e.widget as Text;
    final s = (w.data ?? w.textSpan?.toPlainText() ?? '').replaceAll('⁠', '').replaceAll('\n', ' ').trim();
    if (s.isNotEmpty && !texts.contains(s)) texts.add(s);
  }
  qaErrors.add('[TEXT $step] ${texts.join(' | ')}');
}

Future<void> look(WidgetTester tester, String name) async {
  await shot(tester, name);
  dumpTexts(tester, name);
}

Future<void> signUpNew(WidgetTester tester, {String email = 'tester1114@gmail.com'}) async {
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(RepaintBoundary(key: qaRootKey, child: const SpaceHubApp()));
  await settle(tester);
  await look(tester, 'g01_onboarding');
  for (var i = 0; i < 3; i++) {
    if (!await tapText(tester, '다음', contains: false)) break;
  }
  await tapText(tester, '시작');
  await look(tester, 'g02_login');
  await tapText(tester, '이메일로 가입하고 시작하기');
  await look(tester, 'g03_signup_name');
  await typeInto(tester, '김테스터');
  await tapText(tester, '다음', contains: false);
  await look(tester, 'g04_signup_email');
  await typeInto(tester, email);
  await tapText(tester, '다음', contains: false);
  await typeInto(tester, 'abcd1234');
  await typeInto(tester, 'abcd1234', index: 1);
  await look(tester, 'g05_signup_pw');
  await tapText(tester, '다음', contains: false);
  await look(tester, 'g06_signup_terms');
  await tapText(tester, '전체 동의하기');
  await tapText(tester, '가입하고 시작하기');
  await settle(tester, const Duration(seconds: 2));
  await look(tester, 'g07_welcome');
  await tapText(tester, 'SPACE HUB 시작하기');
  await settle(tester, const Duration(seconds: 3));
  await look(tester, 'g08_home_new');
}
