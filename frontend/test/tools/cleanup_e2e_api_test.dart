// 운영 서버에 남은 backend_e2e_test 데이터를 앱 API로 치운다 (DB 접근 없이) — 시연 화면에 "e2e 펜션" 등이 보이지 않게
//
//   flutter test test/tools/cleanup_e2e_api_test.dart --dart-define=CLEANUP=true --dart-define-from-file=config/prod.json
//
// · 대상은 e2e-guest-<번호>@test.com / e2e-host-<번호>@test.com 계정의 것뿐이다.
//   번호는 서버의 요청 제목 "e2e 요청 <번호>"에서 찾는다 → 다른 사람의 데이터는 건드릴 수 없다.
// · 비밀번호는 password123 — e2e 마지막 단계가 손님 비밀번호를 password456으로 바꾸므로 둘 다 시도한다.
// · 손님 예약이 남아 있으면 서비스가 지워지지 않으므로 손님 예약을 먼저 취소한다(손님 → 사장님 순서).
// · 요청은 지우는 API가 없어 마감한다(목록·홈 "다른 사람들의 요청"에서 빠진다). 서비스는 지운다.
// · 시드가 리뷰를 만들다 남긴 demo-reviewer-* 의 예약도 취소한다(사장님 "예약 요청"에 보이지 않게).
// · 계정 자체와 마감된 요청까지 완전히 지우려면 DB에서 test/cleanup_e2e.sql
// · 다시 실행해도 안전하다 (이미 마감·취소·삭제된 것은 건너뛴다)
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/services/api_service.dart';

const _run = bool.fromEnvironment('CLEANUP');
const _passwords = ['password123', 'password456'];

final _loginTimes = <DateTime>[];
Future<void> _paceLogin() async {
  final now = DateTime.now();
  _loginTimes.removeWhere((t) => now.difference(t) > const Duration(seconds: 61));
  if (_loginTimes.length >= 25) {
    await Future.delayed(_loginTimes.first.add(const Duration(seconds: 61)).difference(now));
    _loginTimes.removeAt(0);
  }
  _loginTimes.add(DateTime.now());
}

Future<bool> _login(String email, String password) async {
  await _paceLogin();
  return ApiService.login(email, password);
}

/// 지금 로그인한 계정의 살아 있는 예약을 모두 취소한다
Future<int> _cancelMine(String email) async {
  var n = 0;
  for (final r in await ApiService.fetchMyReservations()) {
    final status = '${r['reservationStatus']}';
    if (const {'CANCELLED', 'REJECTED', 'COMPLETED', 'EXPIRED'}.contains(status)) continue;
    try {
      await ApiService.cancelReservation('${r['reservationId']}', reason: '테스트 데이터 정리');
      n++;
      // ignore: avoid_print
      print('예약 취소: ${r['reservationId']} ($status, $email)');
    } catch (e) {
      // ignore: avoid_print
      print('예약 취소 실패: ${r['reservationId']} ($status) — $e');
    }
  }
  return n;
}

void main() {
  test('운영 서버 e2e 데이터 치우기', () async {
    // 번호 찾기 — 시연 계정으로 전체 요청을 본다
    expect(await _login('demo-guest-1@spacehub.test', 'spacehub2026'), isTrue);
    final stamps = <String>{
      for (final p in await ApiService.fetchPosts())
        if (RegExp(r'^e2e 요청 (\d{10,})').firstMatch(p.title) case final m?) m.group(1)!,
    };
    // ignore: avoid_print
    print('e2e 실행 번호: $stamps');

    var closed = 0, deleted = 0, cancelled = 0;
    for (final stamp in stamps) {
      for (final who in ['guest', 'host']) {
        final email = 'e2e-$who-$stamp@test.com';
        var ok = false;
        for (final pw in _passwords) {
          if (await _login(email, pw)) {
            ok = true;
            break;
          }
        }
        if (!ok) {
          // ignore: avoid_print
          print('로그인 안 됨(이미 지워짐?): $email');
          continue;
        }
        for (final p in await ApiService.fetchMyPosts()) {
          if (!p.isOpen) continue;
          try {
            await ApiService.closePost(p.id);
            closed++;
            // ignore: avoid_print
            print('요청 마감: ${p.title} ($email)');
          } catch (e) {
            // ignore: avoid_print
            print('요청 마감 실패: ${p.title} — $e');
          }
        }
        if (who == 'guest') cancelled += await _cancelMine(email);
        for (final s in await ApiService.fetchMyServices()) {
          if (await ApiService.deleteService(s.id).catchError((_) => false)) {
            deleted++;
            // ignore: avoid_print
            print('서비스 삭제: ${s.title} ($email)');
          } else {
            // ignore: avoid_print
            print('서비스 삭제 실패(예약이 남아 있을 수 있음): ${s.title}');
          }
        }
      }
    }

    // 시드가 리뷰를 만들다 남긴 예약 (서버 PG가 TOSS라 결제 전에 멈췄다)
    for (var i = 1; i <= 10; i++) {
      final email = 'demo-reviewer-$i@spacehub.test';
      if (!await _login(email, 'spacehub2026')) break;
      cancelled += await _cancelMine(email);
    }
    // ignore: avoid_print
    print('끝: 요청 $closed건 마감, 예약 $cancelled건 취소, 서비스 $deleted곳 삭제');
  }, skip: _run ? false : 'CLEANUP=true 로 실행하세요 (운영 서버의 e2e 데이터를 치워요)', timeout: const Timeout(Duration(minutes: 10)));
}
