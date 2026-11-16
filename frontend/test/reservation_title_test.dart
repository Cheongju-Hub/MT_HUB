import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:space_hub/services/api_service.dart';

/// 실서버 예약 내역: 바로 예약은 "서비스 이름 · 옵션 이름", 견적 수락 예약은 서버 값 그대로, 최신(번호 큰 것)부터.
/// Q344에서 문자열 보간이 빠져 바로 예약 제목이 전부 " · "로 보였다 — 그 회귀를 막는다.
void main() {
  // 가짜 HTTP로 실서버 경로를 본다 — Mock 모드에서는 HTTP를 타지 않아 건너뛴다
  if (ApiService.isMockMode) return;
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  http.Response ok(Object data) => http.Response(jsonEncode({'success': true, 'data': data}), 200, headers: {'content-type': 'application/json; charset=utf-8'});

  test('바로 예약 제목에 서비스 이름, 견적 예약은 그대로, 최신부터', () async {
    final list = await http.runWithClient(ApiService.fetchMyReservations, () => MockClient((r) async {
          if (r.url.path.endsWith('/reservations/me')) {
            return ok([
              {'reservationId': 10, 'quoteId': null, 'serviceTitle': '속리산 숲속 풀빌라', 'optionName': '풀빌라 전체'},
              {'reservationId': 11, 'quoteId': 5, 'serviceTitle': '20명 펜션 찾아요', 'optionName': '20명 펜션 찾아요'},
              {'reservationId': 12, 'quoteId': null, 'serviceTitle': '우마미', 'optionName': '우마미 · 단체석'},
            ]);
          }
          return http.Response('{"success":false,"message":"없음"}', 404);
        }));
    expect(list.map((r) => r['reservationId']), [12, 11, 10]);
    expect(list.map((r) => r['optionName']), ['우마미 · 단체석', '20명 펜션 찾아요', '속리산 숲속 풀빌라 · 풀빌라 전체']);
  });
}
