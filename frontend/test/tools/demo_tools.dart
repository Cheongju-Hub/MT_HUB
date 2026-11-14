// 시연 데이터 도구(seed_demo_data_test / demo_reset_test)가 같이 쓰는 것 — 테스트 파일이 아니라 flutter test가 따로 돌리지 않는다
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:space_hub/models/user_session.dart';
import 'package:space_hub/services/api_service.dart';
import 'package:space_hub/services/demo_catalog.dart';

const demoPassword = 'spacehub2026';
const _base = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://localhost:8080/api');

String demoEmail(String kind, int i) => 'demo-$kind-$i@spacehub.test';
String isoDate(DateTime d) => d.toIso8601String().substring(0, 10);
DateTime today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// 사장님 이름 → demo-host-N 이메일 (서비스 목록에 처음 나온 순서 — 로그인 화면 시연 계정과 같은 규칙)
Map<String, String> demoHostEmails() {
  final m = <String, String>{};
  for (final s in demoServices) {
    m.putIfAbsent(s.host, () => demoEmail('host', m.length + 1));
  }
  return m;
}

// 서버는 IP마다 로그인을 분당 30번까지만 받는다(AuthRateLimitFilter). 최근 1분 동안 25번을 채우면 자리가 날 때까지 기다린다
final _loginTimes = <DateTime>[];
Future<void> _paceLogin() async {
  final now = DateTime.now();
  _loginTimes.removeWhere((t) => now.difference(t) > const Duration(seconds: 61));
  if (_loginTimes.length >= 25) {
    // ignore: avoid_print
    print('로그인 분당 한도 — 잠시 기다려요');
    await Future.delayed(_loginTimes.first.add(const Duration(seconds: 61)).difference(now));
    _loginTimes.removeAt(0);
  }
  _loginTimes.add(DateTime.now());
}

/// 그 계정으로 로그인하고, 없으면 만든다
Future<void> loginAs(String name, String email) async {
  await _paceLogin();
  if (await ApiService.login(email, demoPassword)) return;
  await _paceLogin(); // 가입도 안에서 로그인한다
  expect(await ApiService.signUp(name, email, demoPassword), isTrue, reason: '$email 가입 실패: ${ApiService.lastAuthError}');
}

/// ApiService에 없는 호출용 (예: 결제 없이 결제 완료로 바꾸는 PATCH /reservations/{id}/pay). 실패하면 서버 메시지를 돌려준다
Future<String?> rawCall(String method, String path) async {
  final res = http.Request(method, Uri.parse('$_base$path'))
    ..headers['Authorization'] = 'Bearer ${UserSession.instance.token}';
  final r = await http.Response.fromStream(await res.send());
  if (r.statusCode >= 200 && r.statusCode < 300) return null;
  try {
    return (jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>)['message'] as String? ?? 'HTTP ${r.statusCode}';
  } catch (_) {
    return 'HTTP ${r.statusCode}';
  }
}

Future<List<Map<String, dynamic>>> rawGetList(String path) async {
  final r = await http.get(Uri.parse('$_base$path'), headers: {'Authorization': 'Bearer ${UserSession.instance.token}'});
  final body = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  return ((body['data'] as List?) ?? const []).cast<Map<String, dynamic>>();
}

/// 운영 서버가 결제 없는 결제 완료(PATCH /pay)를 막는지 — I-11 배포 뒤면 true.
/// 서버는 예약을 찾기 전에 막으므로 없는 예약 번호(0)로 물어본다 → 데이터는 바뀌지 않는다
Future<bool> markPaidBlocked() async => (await rawCall('PATCH', '/reservations/0/pay'))?.contains('결제 인증') ?? false;

/// 사장님이 확정한 예약을 결제 완료로 — 지금 운영 서버(PATCH /pay가 열려 있음)에서만 된다.
/// 통합테스트 I-11 수정이 배포되면 실제 결제사 서버에서는 막힌다 → false
Future<bool> tryMarkPaid(String reservationId) async {
  final err = await rawCall('PATCH', '/reservations/$reservationId/pay');
  if (err != null) {
    // ignore: avoid_print
    print('  결제 완료 처리 안 됨($err) — 이 예약은 결제 대기로 남아요');
  }
  return err == null;
}
