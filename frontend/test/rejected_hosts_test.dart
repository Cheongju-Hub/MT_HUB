import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/models/reverse_data.dart';
import 'package:space_hub/models/user_session.dart';
import 'package:space_hub/services/api_service.dart';

/// "내가 거절한 사장님"은 손님이 직접 거절한 곳만 — 백엔드 L-05(수락하면 나머지 자동 거절)가 배포돼도
/// 고르지 않은 사장님이 다음 요청 추천에서 사라지지 않는다 (11/16 Q350)
void main() {
  if (ApiService.isMockMode) return;
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserSession.instance.setUser(name: '손님', email: 'g@test.com', userId: 1);
  });
  tearDown(() {
    UserSession.instance.clear();
    kPosts.clear();
    myRejectedHostIds.clear();
  });

  http.Response ok(Object data) => http.Response(jsonEncode({'success': true, 'data': data}), 200, headers: {'content-type': 'application/json; charset=utf-8'});
  Map<String, dynamic> post(int id, String status) => {
        'postId': id, 'userId': 1, 'userName': '손님', 'title': '요청 $id', 'content': '', 'region': '청주', 'category': 'PENSION',
        'headcount': 20, 'budget': 1000000, 'status': status, 'createdAt': '2026-11-10T10:00:00',
      };
  Map<String, dynamic> quote(int id, int postId, int hostId, String status) => {
        'quoteId': id, 'postId': postId, 'hostId': hostId, 'hostName': 'h$hostId', 'price': 800000, 'description': '', 'status': status,
        'createdAt': '2026-11-10T11:00:00',
      };

  test('수락 뒤 자동 거절된 사장님은 빼지 않고, 직접 거절한 사장님만 기억한다', () async {
    await http.runWithClient(ApiService.fetchPosts, () => MockClient((r) async {
          if (r.url.path.endsWith('/posts')) return ok([post(100, 'CLOSED'), post(101, 'RECRUITING')]);
          if (r.url.query == 'postId=100') return ok([quote(1, 100, 10, 'ACCEPTED'), quote(2, 100, 11, 'REJECTED')]);
          if (r.url.query == 'postId=101') return ok([quote(3, 101, 12, 'REJECTED'), quote(4, 101, 13, 'PENDING')]);
          return http.Response('{"success":false,"message":"없음"}', 404);
        }));
    expect(myRejectedHostIds, {12});
  });
}
