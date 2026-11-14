// 전시 중 시연 장면 되돌리기 — 관람객이 시연 계정으로 수락·결제·제안·확정을 해도 다음 관람객이 같은 장면을 보게 한다
//
//   flutter test test/tools/demo_reset_test.dart --dart-define=DEMO_RESET=true --dart-define-from-file=config/prod.json
//   (지난 예약 리뷰 쓰기 장면도 채우려면 --dart-define=REVIEW_SCENE=true 추가)
//
// 몇 번을 돌려도 같은 결과(이미 맞으면 건너뜀). 로그인 6~9번, 20~40초. 시드(seed_demo_data_test)가 먼저 돌아 있어야 한다
//
// ① demo-guest-1(손님 대표): 열린 대표 요청이 "제안 2개(대표 시드 사장님들), 둘 다 대기"가 아니면 그 요청을 마감하고 새로 올린 뒤
//    시드와 같은 사장님 2명이 다시 제안한다. 지난 관람객이 수락해서 생긴 결제 전 예약은 취소한다(결제한 예약은 그대로 둠 — 환불이 오가므로)
//    → 관람객은 늘 "제안 2개 받은 요청"에서 시작하고, demo-host-2는 그 요청에 새로 견적을 보낼 수 있다
// ② demo-host-2(사장님 대표): 확정을 기다리는 앞으로의 예약이 없으면 demo-guest-6(시드의 가족 모임 손님)이 풀빌라를 바로 예약한다
//    → 사장님 "받은 예약 → 확정" 장면
// ③ REVIEW_SCENE: demo-guest-1에게 "이용 끝·결제 완료·리뷰 안 씀" 예약이 없으면 demo-host-2 풀빌라에 어제 끝난 예약을 만들고
//    확정 → 결제 완료(PATCH /pay). 운영 서버에 통합테스트 I-11 수정이 배포되면 결제 완료가 막히고, 지난 예약은 앱에서도 결제할 수 없다
//    → 그때는 지난 예약을 만들지 않고 ④를 쓰라고 알려 준다
// ④ REVIEW_AHEAD=YYYY-MM-DD(이용 끝나는 날): demo-guest-1이 그 전날~그날 풀빌라를 예약 → demo-host-2 확정 → (I-11 전이면 결제 완료,
//    뒤면 이용일 전에 앱에서 토스 테스트 결제 — 결제 전에 REVIEW_AHEAD 없이 다시 돌리면 ①이 취소하니 바로 결제).
//    날짜가 지나면 "리뷰 쓰기" 장면이 된다. 예: 앱 테스트용 2026-11-21, 전시용 2026-11-23
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/services/api_service.dart';
import 'package:space_hub/services/demo_catalog.dart';

import 'demo_tools.dart';

const _run = bool.fromEnvironment('DEMO_RESET');
const _reviewScene = bool.fromEnvironment('REVIEW_SCENE');
const _reviewAhead = String.fromEnvironment('REVIEW_AHEAD');

void _log(String s) {
  // ignore: avoid_print
  print(s);
}

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

void main() {
  test('시연 장면 되돌리기', () async {
    final hostEmail = demoHostEmails();
    final hosts = hostEmail.keys.toList(); // demo-host-N 순서
    final main = demoRequests[0]; // demo-guest-1의 대표 요청
    final guest1 = demoEmail('guest', 1);
    final host2Name = hosts[1];
    final host2 = hostEmail[host2Name]!;

    // ── demo-host-2의 서비스·옵션 (예약 장면에 쓴다) ──
    await loginAs(host2Name, host2);
    final host2Services = await ApiService.fetchMyServices();
    expect(host2Services.isNotEmpty && host2Services.first.options.isNotEmpty, isTrue, reason: '$host2 서비스가 없어요 — 시드를 먼저 돌리세요');
    final host2Option = host2Services.first.options.first;
    final host2Received = await ApiService.fetchHostReservations();

    // ── ① demo-guest-1 대표 요청 ──
    await loginAs(main.author, guest1);
    var fresh = false;
    for (final p in await ApiService.fetchMyPosts()) {
      if (!p.isOpen || p.title != main.title) continue;
      final quotes = await rawGetList('/quotes?postId=${p.id}');
      final seededHosts = main.bids.map((b) => b.host).toSet();
      final ok = !fresh && quotes.length == main.bids.length &&
          quotes.every((q) => q['status'] == 'PENDING' && seededHosts.contains(q['hostName']));
      if (ok) {
        fresh = true;
        _log('① 대표 요청 그대로 둠 (요청 ${p.id}, 제안 ${quotes.length}개 대기)');
      } else {
        await ApiService.closePost(p.id);
        _log('① 지난 관람객이 쓴 요청 마감: ${p.id} (제안 ${quotes.length}개)');
      }
    }
    final t = today();
    for (final r in await ApiService.fetchMyReservations()) {
      final start = _date(r['startDate']);
      final unpaidOpen = r['paymentStatus'] == 'PENDING' && r['reservationStatus'] != 'CANCELLED';
      final aheadScene = _reviewAhead.isNotEmpty && _date(r['endDate']) == DateTime.tryParse(_reviewAhead); // ④가 만든, 결제 기다리는 예약
      if (unpaidOpen && !aheadScene && start != null && start.isAfter(t)) {
        await ApiService.cancelReservation('${r['reservationId']}', reason: '시연 초기화');
        _log('① 결제 전 예약 취소: ${r['reservationId']}');
      }
    }
    if (!fresh) {
      final start = t.add(const Duration(days: 14));
      final post = await ApiService.createPost({
        'title': main.title, 'cat': main.category, 'region': main.region, 'headcount': '${main.people}', 'budget': '${main.budgetMan * 10000}',
        'startDateIso': isoDate(start), 'endDateIso': isoDate(start.add(Duration(days: main.nights))),
        'detail': main.detail,
      });
      for (final b in main.bids) {
        await loginAs(b.host, hostEmail[b.host]!);
        await ApiService.createQuote(postId: post.id, price: b.priceMan * 10000, description: b.message);
      }
      _log('① 대표 요청 새로 올림: ${post.id} (제안 ${main.bids.length}개)');
    }

    // ── ② demo-host-2 받은 예약 ──
    final waiting = host2Received.where((r) => r['reservationStatus'] == 'PENDING' && (_date(r['startDate'])?.isAfter(t) ?? false));
    if (waiting.isNotEmpty) {
      _log('② 확정 기다리는 예약 있음 (${waiting.length}건)');
    } else {
      final booker = demoRequests.length > 5 ? demoRequests[5].author : '시연 손님';
      await loginAs(booker, demoEmail('guest', 6));
      final start = t.add(const Duration(days: 21));
      final people = host2Option.capacity < 15 ? host2Option.capacity : 15;
      final id = await ApiService.createReservation(optionId: host2Option.id, startDate: start, endDate: start.add(const Duration(days: 2)), headcount: people);
      _log('② $booker → ${host2Services.first.title} 바로 예약: $id (확정 대기)');
    }

    // ── ③ demo-guest-1 리뷰 쓰기 장면 ──
    if (_reviewScene) {
      await loginAs(main.author, guest1);
      final reviewed = (await rawGetList('/reviews/me')).map((r) => '${r['reservationId']}').toSet();
      final ready = (await ApiService.fetchMyReservations()).where((r) =>
          r['reservationStatus'] == 'CONFIRMED' && r['paymentStatus'] == 'PAID' &&
          !(_date(r['endDate'] ?? r['startDate'])?.isAfter(t) ?? false) && !reviewed.contains('${r['reservationId']}'));
      if (ready.isNotEmpty) {
        _log('③ 리뷰 쓸 예약 있음 (${ready.length}건)');
      } else if (await markPaidBlocked()) {
        // 지난 예약을 만들면 결제도 취소도 못 하는 "결제 대기" 예약만 남는다(앱은 지난 미결제 예약에 결제를 권하지 않음)
        _log('③ 서버가 결제 없는 결제 완료를 막아요(I-11 배포 뒤) — 지난 예약은 만들지 않음. '
            '이용일 전에 --dart-define=REVIEW_AHEAD=YYYY-MM-DD(이용 끝나는 날)로 미리 만들고 앱에서 토스 테스트 결제');
      } else {
        final start = t.subtract(const Duration(days: 2));
        final people = host2Option.capacity < 10 ? host2Option.capacity : 10;
        final id = await ApiService.createReservation(optionId: host2Option.id, startDate: start, endDate: start.add(const Duration(days: 1)), headcount: people);
        await loginAs(host2Name, host2);
        expect(await ApiService.confirmReservation(id), isTrue, reason: '리뷰 장면 예약 확정 실패');
        await loginAs(main.author, guest1);
        final paid = await tryMarkPaid(id);
        _log(paid ? '③ 어제 끝난 결제 완료 예약 만듦: $id (마이 → 리뷰 쓰기)' : '③ 예약 $id 확정까지만 — 앱에서 demo-guest-1로 토스 테스트 결제 한 번 해 주세요');
      }
    }

    // ── ④ REVIEW_AHEAD: 리뷰 장면을 미리 — I-11 뒤에는 이용일이 지나면 결제가 안 되므로, 이용 전에 결제해 두고 날짜가 지나가게 한다 ──
    if (_reviewAhead.isNotEmpty) {
      final end = DateTime.tryParse(_reviewAhead);
      final start = end?.subtract(const Duration(days: 1));
      expect(start != null && start.isAfter(t), isTrue, reason: 'REVIEW_AHEAD는 모레 이후 날짜(이용 끝나는 날, YYYY-MM-DD)로 주세요');
      await loginAs(main.author, guest1);
      final same = (await ApiService.fetchMyReservations()).where((r) =>
          r['reservationStatus'] != 'CANCELLED' && r['reservationStatus'] != 'REJECTED' && _date(r['endDate']) == end);
      if (same.isNotEmpty) {
        _log('④ $_reviewAhead에 끝나는 예약 이미 있음: ${same.first['reservationId']} (${same.first['paymentStatus']})');
      } else {
        final people = host2Option.capacity < 10 ? host2Option.capacity : 10;
        final id = await ApiService.createReservation(optionId: host2Option.id, startDate: start!, endDate: end!, headcount: people);
        await loginAs(host2Name, host2);
        expect(await ApiService.confirmReservation(id), isTrue, reason: '리뷰 장면 예약 확정 실패');
        await loginAs(main.author, guest1);
        final paid = !await markPaidBlocked() && await tryMarkPaid(id);
        _log(paid
            ? '④ $_reviewAhead에 끝나는 결제 완료 예약 만듦: $id — 그 다음 날부터 리뷰 쓰기 장면'
            : '④ 예약 $id 확정까지 만듦 — ${isoDate(start)} 전에 앱에서 demo-guest-1로 이 예약을 토스 테스트 결제해 주세요');
      }
    }
  }, skip: _run ? false : 'DEMO_RESET=true 로 실행하세요 (실제 서버 데이터를 바꿔요)', timeout: const Timeout(Duration(minutes: 5)));
}
