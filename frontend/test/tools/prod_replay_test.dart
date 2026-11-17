// 운영 GET 응답을 저장해 둔 것(build/prod_snapshot/<계정>/)으로 실서버 경로 화면을 돈다 — CI에 넣지 않는 도구.
// FakeBackend는 우리가 만든 깔끔한 데이터라, 운영 데이터의 빈 칸(null)·옛 모양이 화면에서 " · "나 "null"이 되는 걸 못 잡는다(Q347).
//
// 1) flutter test test/tools/prod_replay_test.dart --dart-define=REPLAY_ACCOUNT=demo-guest-1
//    → 저장 안 된 GET은 build/prod_snapshot/<계정>/missing.txt 에 남고 빈 응답으로 넘어간다
// 2) powershell -ExecutionPolicy Bypass -File test/tools/prod_snapshot.ps1 -Account demo-guest-1
//    → login.json과 missing.txt의 GET을 운영에서 받아 저장 (로그인 + GET만, 쓰기 없음)
// 3) (선택) 전시 날 화면 미리 보기: --dart-define=REPLAY_DATE=2026-11-24 → build/qa/prod_replay_<계정>_2026-11-24/ (앱 날짜 계산은 clock.now(), Q352)
// 1)·2)를 missing.txt가 빌 때까지 반복한 뒤 build/qa/prod_replay_<계정>/suspicious.txt·ellipsis.txt·errors.txt와 스크린샷을 본다.
// 쓰기(POST/PATCH/DELETE)는 운영에 보내지 않고 테스트 안에서 실패로 돌려준다.
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:space_hub/main.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/models/user_session.dart';
import 'package:space_hub/services/api_service.dart';
import 'package:space_hub/services/notification_service.dart';

import '../qa/qa_harness.dart';

const _account = String.fromEnvironment('REPLAY_ACCOUNT', defaultValue: 'demo-guest-1');
/// 그날로 보기 — 예: --dart-define=REPLAY_DATE=2026-11-24 (전시 날 관람객이 볼 화면: 지난 요청·D-day·이용 완료). 비우면 오늘
const _replayDate = String.fromEnvironment('REPLAY_DATE');
String get _out => _replayDate.isEmpty ? 'prod_replay_$_account' : 'prod_replay_${_account}_$_replayDate';

/// 요청 하나 → 저장 파일 이름 (prod_snapshot.ps1과 같은 규칙: 영문·숫자 말고는 _)
String snapshotName(String method, String pathAndQuery) => '${method}_$pathAndQuery'.replaceAll(RegExp(r'[^A-Za-z0-9]'), '_');

void main() {
  if (ApiService.isMockMode) return;
  setUpAll(loadQaFonts);
  final dir = Directory('build/prod_snapshot/$_account');
  final missing = <String>{};

  http.Response bytes(List<int> b, [int code = 200]) => http.Response.bytes(b, code, headers: {'content-type': 'application/json; charset=utf-8'});
  http.Response ok(Object? data) => bytes(utf8.encode(jsonEncode({'success': true, 'data': data})));

  final client = MockClient((req) async {
    final path = req.url.path.replaceFirst('/api', '');
    final pq = req.url.hasQuery ? '$path?${req.url.query}' : path;
    if (req.method == 'POST' && (path == '/users/login' || path == '/users/refresh')) {
      final f = File('${dir.path}/login.json');
      if (!f.existsSync()) {
        missing.add('LOGIN');
        return bytes(utf8.encode('{"success":false,"message":"login.json 없음 — prod_snapshot.ps1 먼저"}'), 401);
      }
      return bytes(f.readAsBytesSync());
    }
    if (req.method != 'GET') return bytes(utf8.encode('{"success":false,"message":"재생 중 — 쓰기는 보내지 않아요"}'), 500);
    final f = File('${dir.path}/${snapshotName('GET', pq)}.json');
    if (f.existsSync()) return bytes(f.readAsBytesSync());
    missing.add(pq);
    // 목록 경로가 대부분이라 빈 목록으로 넘긴다 — 다음 실행 전에 실제 응답을 받아 둔다
    return ok(const []);
  });

  testWidgets('운영 데이터 재생: $_account', (tester) async {
    setUpQaView(tester, folder: _out);
    // 앞 실행(응답을 덜 받은 상태)의 스크린샷이 남으면 "제안 0" 같은 옛 화면을 지금 것으로 착각한다 — 지우고 시작
    final out = Directory('build/qa/$_out');
    for (final f in out.listSync().whereType<File>()) {
      if (f.path.endsWith('.png') || f.path.endsWith('suspicious.txt')) f.deleteSync();
    }
    // 앱 날짜 계산은 clock.now()를 쓴다 — 시계를 그날 10시로 옮기되 pump 시간만큼은 흐르게
    final outer = clock; // withClock 안에서 clock은 새 시계 자신이라, 바깥(테스트 가짜 시간) 시계를 잡아 둔다
    final base = outer.now();
    final shift = _replayDate.isEmpty ? Duration.zero : DateTime.parse('${_replayDate}T10:00:00').difference(base);
    await withClock(Clock(() => outer.now().add(shift)), () => http.runWithClient(() async {
      SharedPreferences.setMockInitialValues({'hasSeenOnboarding': true});
      await tester.pumpWidget(RepaintBoundary(key: qaRootKey, child: const SpaceHubApp()));
      await settle(tester);
      await skipOnboarding(tester);
      await tapText(tester, '이메일로 로그인');
      await settle(tester);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), '$_account@spacehub.test');
      await tester.enterText(fields.at(1), 'replay');
      await settle(tester);
      await tapText(tester, '로그인', contains: false, last: true);
      await settle(tester, const Duration(seconds: 3));

      await shot(tester, '01_home');
      // ignore: avoid_print
      print('kPosts ${kPosts.length}개, 내 글: ${kPosts.where((p) => p.userId == UserSession.instance.userId).map((p) => '${p.id}(제안 ${p.bids.length})').join(', ')}');
      // 손님 홈의 핵심 버튼 — 진행 중 내 요청의 "제안 N개 비교하고 고르기"
      if (await tapText(tester, '비교하고 고르기')) {
        await settle(tester, const Duration(seconds: 2));
        await shot(tester, '01b_compare');
        // ignore: avoid_print
        print('비교 화면 뒤 내 글: ${kPosts.where((p) => p.userId == UserSession.instance.userId).map((p) => '${p.id}(제안 ${p.bids.length})').join(', ')}');
        await _pop(tester);
        await settle(tester);
      }
      await scrollShot(tester, '02_home_scrolled');
      await scrollShot(tester, '03_home_bottom', by: 1400);
      await tab(tester, '탐색');
      await settle(tester);
      await shot(tester, '04_explore');
      await scrollShot(tester, '05_explore_scrolled');
      final firstService = kServices.firstOrNull;
      if (firstService != null && await tapText(tester, firstService.title)) {
        await settle(tester);
        await shot(tester, '06_service');
        await scrollShot(tester, '07_service_scrolled', by: 900);
        await _pop(tester);
      }
      // 상세에서 나온 뒤 목록이 아래로 내려가 있어 맨 위의 "요청 보드" 탭이 안 보였다 — 목록을 맨 위로
      await _top(tester);
      await tapText(tester, '요청 보드');
      await settle(tester);
      await shot(tester, '08_board');
      await scrollShot(tester, '09_board_scrolled');
      final myPost = kPosts.where((p) => p.userId == UserSession.instance.userId).firstOrNull ?? kPosts.firstOrNull;
      if (myPost != null && await tapText(tester, myPost.title)) {
        await settle(tester);
        await shot(tester, '10_post');
        await scrollShot(tester, '11_post_scrolled', by: 900);
        await _pop(tester);
      }
      await tab(tester, '채팅');
      await settle(tester);
      await shot(tester, '12_chats');
      final room = kChatRooms.firstOrNull;
      if (room != null && await tapText(tester, room.hostName)) {
        await settle(tester, const Duration(seconds: 2));
        await shot(tester, '13_chat_room');
        await _pop(tester);
      }
      await tab(tester, '마이');
      await settle(tester);
      await shot(tester, '14_my');
      for (final (label, name) in [('예약 내역', '15_reservations'), ('받은 예약', '16_host_reservations'), ('보낸 견적', '17_host_quotes'), ('받은 리뷰', '18_host_reviews'), ('찜', '19_wishes')]) {
        if (await tapText(tester, label, contains: false)) {
          await settle(tester, const Duration(seconds: 2));
          await shot(tester, name);
          await _pop(tester);
          await settle(tester);
        }
      }
      writeQaReport();
      NotificationService.instance.stop();
      await tester.pumpWidget(const SizedBox());
      await settle(tester, const Duration(seconds: 11));
    }, () => client));
    UserSession.instance.clear();
    kPosts.clear();
    kServices.clear();
    kChatRooms.clear();
    dir.createSync(recursive: true);
    File('${dir.path}/missing.txt').writeAsStringSync(missing.join('\n'));
    // ignore: avoid_print
    print('재생 끝 — 저장 안 된 요청 ${missing.length}개 (${dir.path}/missing.txt)');
  });
}

/// 맨 위 화면 닫기 — 스크롤한 상세 화면은 뒤로 아이콘이 화면 밖이라 harness `back()`의 아이콘 탭이 빗나갔다
Future<void> _pop(WidgetTester tester) async {
  await Navigator.of(tester.element(find.byType(Scaffold).last)).maybePop();
  await settle(tester);
}

/// 보이는 세로 목록을 모두 맨 위로 — 탭을 다시 누르거나 끌어 올리는 것으로는 탐색 목록이 맨 위로 오지 않았다
Future<void> _top(WidgetTester tester) async {
  for (final e in find.byType(Scrollable).hitTestable().evaluate()) {
    final s = (e as StatefulElement).state as ScrollableState;
    if (s.position.axis == Axis.vertical && s.position.pixels > 0) s.position.jumpTo(0);
  }
  await settle(tester);
}
