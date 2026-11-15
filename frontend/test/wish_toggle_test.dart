import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:space_hub/models/user_session.dart';
import 'package:space_hub/services/api_service.dart';

/// 찜: 서버가 실패하면 하트를 되돌린다 (전에는 실패를 삼켜 하트가 찬 채로 남았다)
void main() {
  // 가짜 HTTP로 실서버 경로를 본다 — Mock 모드(MOCK_MODE=true)에서는 HTTP를 타지 않아 건너뛴다
  if (ApiService.isMockMode) return;
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    wishedServiceIds.value = {};
    wishedPostIds.value = {};
  });

  test('서버 5xx면 찜이 되돌려지고 false', () async {
    final ok = await http.runWithClient(() => ApiService.toggleWish('7'), () => MockClient((_) async => http.Response('{"success":false,"message":"서버 오류"}', 500)));
    expect(ok, isFalse);
    expect(wishedServiceIds.value, isEmpty);
  });

  test('성공하면 찜 상태가 남고, 다시 누르면 해제', () async {
    final requests = <String>[];
    Future<bool> run(String id, {bool post = false}) => http.runWithClient(() => ApiService.toggleWish(id, post: post), () => MockClient((r) async {
          requests.add('${r.method} ${r.url.path}');
          return http.Response('{"success":true,"data":null}', 200);
        }));
    expect(await run('7'), isTrue);
    expect(wishedServiceIds.value, {'7'});
    expect(await run('7'), isTrue);
    expect(wishedServiceIds.value, isEmpty);
    expect(await run('3', post: true), isTrue);
    expect(wishedPostIds.value, {'3'});
    expect(requests.map((r) => r.replaceFirst(RegExp(r' .*?/wishes'), ' /wishes')),['POST /wishes/7', 'DELETE /wishes/7', 'POST /wishes/posts/3']);
  });
}
