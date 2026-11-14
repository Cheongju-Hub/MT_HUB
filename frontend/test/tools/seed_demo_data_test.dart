// 시연용 데모 데이터를 실제 서버에 넣는다 — Mock 앱과 같은 내용(lib/services/demo_catalog.dart)
//
//   flutter test test/tools/seed_demo_data_test.dart --dart-define=SEED=true --dart-define-from-file=config/prod.json
//
// · 사장님·손님 계정은 demo-*@spacehub.test, 비밀번호 spacehub2026 로 만든다 (시연 때 그대로 로그인 가능)
// · 다시 실행해도 같은 서비스·요청은 건너뛴다. 이미 있는 서비스라도 리뷰가 하나도 없으면 리뷰만 채운다
// · 리뷰는 "지난 날짜 예약 → 사장님 확정 → (가능하면) 결제 완료 → 리뷰" 순서로 만든다.
//   서버의 리뷰 조건은 확정된 예약이라 결제 없이도 들어간다. 결제 완료는 PATCH /pay가 열린 서버에서만 (demo_tools.tryMarkPaid)
//   — 11/9 첫 시드는 토스 결제 서버라 리뷰를 통째로 건너뛰었다(전시 서비스 별점이 모두 비어 있던 이유)
// · 전시 중 "요청 마감·받은 예약 없음"을 되돌리는 건 demo_reset_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/services/api_service.dart';
import 'package:space_hub/services/demo_catalog.dart';

import 'demo_tools.dart';

const _run = bool.fromEnvironment('SEED');

// TestWidgetsFlutterBinding을 켜면 모든 HTTP 요청이 400으로 막혀 실서버에 닿지 않는다(첫 실행이 "가입 실패"로 끝난 이유).
// backend_e2e_test처럼 바인딩 없이 순수 test로 실행한다
void main() {
  test('데모 데이터 넣기', () async {
    final hostEmail = demoHostEmails();
    var reviewerNo = 0;

    // ── 사장님 서비스와 리뷰 ──
    for (final s in demoServices) {
      final email = hostEmail[s.host]!;
      await loginAs(s.host, email);
      ServiceItem? existing;
      for (final m in await ApiService.fetchMyServices()) {
        if (m.title == s.title) existing = m;
      }
      String serviceId;
      String? firstOption;
      if (existing != null) {
        serviceId = existing.id;
        firstOption = existing.options.isEmpty ? null : existing.options.first.id;
        if ((await ApiService.fetchServiceReviews(serviceId) ?? const []).isNotEmpty) {
          // ignore: avoid_print
          print('건너뜀(이미 있음): ${s.title}');
          reviewerNo += s.reviews.length; // 리뷰 계정 번호를 처음 시드와 같게 유지
          continue;
        }
        // ignore: avoid_print
        print('리뷰만 채움: ${s.title}');
      } else {
        final id = await ApiService.createService(title: s.title, description: s.description, region: s.region, categoryLabel: s.category);
        expect(id, isNotNull, reason: '${s.title} 등록 실패');
        serviceId = id!;
        for (final o in s.options) {
          final oid = await ApiService.addServiceOption(
            serviceId: serviceId, name: o.name, description: o.description, price: o.price,
            capacity: o.capacity, baseCapacity: o.baseCapacity, amenities: o.amenities,
          );
          firstOption ??= oid;
        }
        // ignore: avoid_print
        print('서비스 등록: ${s.title} (옵션 ${s.options.length})');
      }
      if (firstOption == null) continue;

      // 지난 날짜 예약(손님) → 확정(사장님) → 결제 완료 시도·리뷰(손님)
      final capacity = s.options.first.capacity;
      for (final r in s.reviews) {
        reviewerNo++;
        final reviewer = demoEmail('reviewer', reviewerNo);
        await loginAs(r.guest, reviewer);
        final start = today().subtract(Duration(days: 10 + reviewerNo));
        final reservationId = await ApiService.createReservation(
            optionId: firstOption, startDate: start, endDate: start.add(const Duration(days: 1)), headcount: capacity < 10 ? capacity : 10);
        await loginAs(s.host, email);
        expect(await ApiService.confirmReservation(reservationId), isTrue, reason: '${s.title} 예약 확정 실패');
        await loginAs(r.guest, reviewer);
        await tryMarkPaid(reservationId);
        expect(await ApiService.createReview(reservationId: reservationId, rating: r.rating, content: r.comment), isTrue,
            reason: '${s.title} 리뷰 실패 — 서버 리뷰 조건이 바뀌었는지 확인');
      }
      if (s.reviews.isNotEmpty) {
        // ignore: avoid_print
        print('  리뷰 ${s.reviews.length}개');
      }
    }

    // ── 손님 요청과 사장님 제안 ──
    for (var i = 0; i < demoRequests.length; i++) {
      final q = demoRequests[i];
      await loginAs(q.author, demoEmail('guest', i + 1));
      if ((await ApiService.fetchMyPosts()).any((p) => p.title == q.title)) {
        // ignore: avoid_print
        print('건너뜀(이미 있음): ${q.title}');
        continue;
      }
      final start = today().add(Duration(days: q.daysAhead));
      final post = await ApiService.createPost({
        'title': q.title, 'cat': q.category, 'region': q.region, 'headcount': '${q.people}', 'budget': '${q.budgetMan * 10000}',
        'startDateIso': isoDate(start), 'endDateIso': isoDate(start.add(Duration(days: q.nights))),
        'detail': q.detail,
      });
      for (final b in q.bids) {
        final email = hostEmail[b.host];
        if (email == null) continue;
        await loginAs(b.host, email);
        await ApiService.createQuote(postId: post.id, price: b.priceMan * 10000, description: b.message);
      }
      // ignore: avoid_print
      print('요청 등록: ${q.title} (제안 ${q.bids.length})');
    }
  }, skip: _run ? false : 'SEED=true 로 실행하세요 (실제 서버에 데이터를 넣어요)', timeout: const Timeout(Duration(minutes: 20)));
}
