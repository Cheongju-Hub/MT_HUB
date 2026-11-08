// 시연용 데모 데이터를 실제 서버에 넣는다 — Mock 앱과 같은 내용(lib/services/demo_catalog.dart)
//
//   flutter test test/tools/seed_demo_data_test.dart --dart-define=SEED=true --dart-define-from-file=config/prod.json
//
// · 사장님·손님 계정은 demo-*@spacehub.test, 비밀번호 spacehub2026 로 만든다 (시연 때 그대로 로그인 가능)
// · 다시 실행해도 같은 서비스·요청은 건너뛴다
// · 리뷰는 예약 → 결제 → 리뷰 순서로 만든다. 서버의 PAYMENT_PROVIDER 가 mock 이어야 결제가 바로 끝난다
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/payment.dart';
import 'package:space_hub/services/api_service.dart';
import 'package:space_hub/services/demo_catalog.dart';

const _run = bool.fromEnvironment('SEED');
const _password = 'spacehub2026';

String _email(String kind, int i) => 'demo-$kind-$i@spacehub.test';
String _iso(DateTime d) => d.toIso8601String().substring(0, 10);

// 서버는 IP마다 로그인을 분당 30번까지만 받는다(AuthRateLimitFilter). 시드는 사장님·손님을 자주 바꿔 로그인하므로
// 최근 1분 동안 25번을 채우면 자리가 날 때까지 기다린다 (backend_e2e_test와 같은 방식)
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

Future<void> _as(String name, String email) async {
  await _paceLogin();
  if (await ApiService.login(email, _password)) return;
  await _paceLogin(); // 가입도 안에서 로그인한다
  expect(await ApiService.signUp(name, email, _password), isTrue, reason: '$email 가입 실패: ${ApiService.lastAuthError}');
}

// TestWidgetsFlutterBinding을 켜면 모든 HTTP 요청이 400으로 막혀 실서버에 닿지 않는다(첫 실행이 "가입 실패"로 끝난 이유).
// backend_e2e_test처럼 바인딩 없이 순수 test로 실행한다
void main() {
  test('데모 데이터 넣기', () async {
    final hostEmail = <String, String>{};
    var guestNo = 0;
    var reviewsSkipped = false;

    // ── 사장님 서비스와 리뷰 ──
    for (var i = 0; i < demoServices.length; i++) {
      final s = demoServices[i];
      final email = hostEmail.putIfAbsent(s.host, () => _email('host', hostEmail.length + 1));
      await _as(s.host, email);
      if ((await ApiService.fetchMyServices()).any((m) => m.title == s.title)) {
        // ignore: avoid_print
        print('건너뜀(이미 있음): ${s.title}');
        continue;
      }
      final serviceId = await ApiService.createService(title: s.title, description: s.description, region: s.region, categoryLabel: s.category);
      expect(serviceId, isNotNull, reason: '${s.title} 등록 실패');
      String? firstOption;
      for (final o in s.options) {
        final id = await ApiService.addServiceOption(
          serviceId: serviceId!, name: o.name, description: o.description, price: o.price,
          capacity: o.capacity, baseCapacity: o.baseCapacity, amenities: o.amenities,
        );
        firstOption ??= id;
      }
      // ignore: avoid_print
      print('서비스 등록: ${s.title} (옵션 ${s.options.length})');

      if (reviewsSkipped) continue;
      for (final r in s.reviews) {
        guestNo++;
        await _as(r.guest, _email('reviewer', guestNo));
        final start = DateTime.now().add(Duration(days: 60 + guestNo));
        final reservationId = await ApiService.createReservation(optionId: firstOption!, startDate: start, endDate: start.add(const Duration(days: 1)), headcount: 10);
        final prepare = await ApiService.preparePayment(reservationId: reservationId, method: PayMethod.card, amount: s.options.first.price);
        if (prepare.pgProvider != null) {
          // ignore: avoid_print
          print('서버가 실제 PG(${prepare.pgProvider})를 쓰고 있어 리뷰는 넣지 않아요. PAYMENT_PROVIDER=mock 으로 다시 실행하세요.');
          reviewsSkipped = true;
          break;
        }
        await ApiService.confirmPayment(reservationId: reservationId, prepare: prepare, method: PayMethod.card);
        expect(await ApiService.createReview(reservationId: reservationId, rating: r.rating, content: r.comment), isTrue);
      }
    }

    // ── 손님 요청과 사장님 제안 ──
    for (var i = 0; i < demoRequests.length; i++) {
      final q = demoRequests[i];
      await _as(q.author, _email('guest', i + 1));
      if ((await ApiService.fetchMyPosts()).any((p) => p.title == q.title)) {
        // ignore: avoid_print
        print('건너뜀(이미 있음): ${q.title}');
        continue;
      }
      final start = DateTime.now().add(Duration(days: q.daysAhead));
      final post = await ApiService.createPost({
        'title': q.title, 'cat': q.category, 'region': q.region, 'headcount': '${q.people}', 'budget': '${q.budgetMan * 10000}',
        'startDateIso': _iso(start), 'endDateIso': _iso(start.add(Duration(days: q.nights))),
        'detail': q.detail,
      });
      for (final b in q.bids) {
        final email = hostEmail[b.host];
        if (email == null) continue;
        await _as(b.host, email);
        await ApiService.createQuote(postId: post.id, price: b.priceMan * 10000, description: b.message);
      }
      // ignore: avoid_print
      print('요청 등록: ${q.title} (제안 ${q.bids.length})');
    }
  }, skip: _run ? false : 'SEED=true 로 실행하세요 (실제 서버에 데이터를 넣어요)', timeout: const Timeout(Duration(minutes: 15)));
}
