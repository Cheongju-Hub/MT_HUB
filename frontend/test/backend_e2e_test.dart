import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/models/payment.dart';
import 'package:space_hub/models/reverse_data.dart' show myRejectedQuotePosts, myRejectedHostIds;
import 'package:space_hub/models/user_session.dart';
import 'package:space_hub/services/api_service.dart';
import 'package:space_hub/services/chat_socket_service.dart';

// ════════════════════════════════════════════════════════════
// 프론트 ApiService ↔ 실제 백엔드 연동 테스트
//  · 화면 없이, 앱이 쓰는 API 코드(요청 만들기 + 응답 읽기)를 그대로 실행해서 계약이 맞는지 확인한다.
//  · 실행 중인 백엔드가 필요하다 (기본 http://localhost:8080/api). 평소 `flutter test`에서는 건너뛴다.
//
//    flutter test test/backend_e2e_test.dart --dart-define=E2E=true
//    flutter test test/backend_e2e_test.dart --dart-define=E2E=true --dart-define=API_BASE_URL=http://localhost:8080/api
//
//  · 테스트가 만든 계정/데이터는 e2e-* 이메일로 남으니, 끝나면 test/cleanup_e2e.sql 로 지운다.
// ════════════════════════════════════════════════════════════
const _run = bool.fromEnvironment('E2E');
// 앱과 같은 서버 주소 — 직접 http로 확인하는 테스트도 실서버(--dart-define-from-file=config/prod.json)를 보게
const _apiBase = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://localhost:8080/api');

// 서버는 IP마다 로그인을 분당 30번까지만 받는다(AuthRateLimitFilter). 테스트는 손님↔사장님을 자주 바꿔 로그인하므로
// 최근 1분 동안 25번을 채우면 자리가 날 때까지 기다린다. 가입(signUp)도 안에서 로그인하므로 같이 센다.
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

Future<bool> _signUp(String name, String email, String password) async {
  await _paceLogin();
  return ApiService.signUp(name, email, password);
}

void main() {
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final hostEmail = 'e2e-host-$stamp@test.com';
  final guestEmail = 'e2e-guest-$stamp@test.com';
  const password = 'password123';

  late String serviceId;
  late String restaurantId;
  late String chatRoomId;
  late String optionId;
  late String postId;
  late String quoteId;
  late String reservationId;
  // 실서버가 실제 PG(TOSS)에 연결돼 있으면 테스트가 결제 승인을 못 하므로, 결제에 이어지는 확인은 건너뛴다
  var paid = false;
  final tomorrow = DateTime.now().add(const Duration(days: 30));

  Future<void> asHost() async => expect(await _login(hostEmail, password), isTrue);
  Future<void> asGuest() async => expect(await _login(guestEmail, password), isTrue);

  group('프론트 ↔ 백엔드 연동', skip: _run ? false : 'E2E=true 로 실행하세요 (백엔드 필요)', () {
    test('회원가입 후 로그인 정보를 받는다 (호스트, 게스트)', () async {
      expect(await _signUp('호스트', hostEmail, password), isTrue);
      expect(UserSession.instance.token, isNotEmpty);
      expect(UserSession.instance.userId, isNotNull);
      expect(await _signUp('게스트', guestEmail, password), isTrue);
      expect(await _login(guestEmail, 'wrong-password'), isFalse);
      await asGuest();
      final me = await ApiService.fetchMe();
      expect(me['email'], guestEmail);
    });

    test('호스트가 5개 카테고리 서비스를 등록하고 목록에서 새 카테고리 이름으로 읽힌다', () async {
      await asHost();
      const labels = ['펜션', '전세버스', '식당', '워크숍', '파티룸'];
      final ids = <String, String>{};
      for (final label in labels) {
        final id = await ApiService.createService(
            title: 'e2e $label', description: '설명', region: '충북 청주', categoryLabel: label);
        expect(id, isNotNull, reason: '$label 서비스 등록');
        ids[label] = id;
        final opt = await ApiService.addServiceOption(
            serviceId: id, name: '$label 옵션', description: '설명', price: 300000, capacity: 20);
        expect(opt, isNotNull, reason: '$label 옵션 등록');
      }
      serviceId = ids['펜션']!;
      restaurantId = ids['식당']!;

      final services = await ApiService.fetchServices();
      for (final label in labels) {
        final found = services.where((s) => s.id == ids[label]).toList();
        expect(found, hasLength(1), reason: '$label 목록 조회');
        expect(found.first.category, label, reason: '$label 카테고리 표시명');
        expect(found.first.options, isNotEmpty);
        expect(found.first.hostName, isNotEmpty);
      }
      optionId = services.firstWhere((s) => s.id == serviceId).options.first.id;

      final mine = await ApiService.fetchMyServices();
      expect(mine.map((s) => s.id), containsAll(ids.values));
    });

    test('게스트가 견적 요청을 등록하면 다른 계정에서도 목록에 보인다', () async {
      await asGuest();
      final created = await ApiService.createPost({
        'title': 'e2e 요청 $stamp',
        'cat': '펜션',
        'region': '충북 청주',
        'headcount': '20',
        'budget': '1000000',
        'startDateIso': tomorrow.toIso8601String().split('T').first,
        'endDateIso': tomorrow.add(const Duration(days: 1)).toIso8601String().split('T').first,
        'detail': '바비큐 가능한 곳',
      });
      postId = created.id;
      expect(created.cat, '펜션');
      expect(created.status, 'RECRUITING');

      await asHost(); // 다른 기기/계정에서 조회
      final posts = await ApiService.fetchPosts();
      expect(posts.map((p) => p.id), contains(postId));
      final seen = posts.firstWhere((p) => p.id == postId);
      expect(seen.authorName, '게스트');
      expect(seen.cat, '펜션');

      await asGuest();
      expect((await ApiService.fetchMyPosts()).map((p) => p.id), contains(postId));
    });

    test('등록할 수 없는 값은 사용자에게 알릴 수 있도록 예외로 올라온다', () async {
      await asGuest();
      // 서버가 거부하면(예: 필수값 누락) 조용히 넘어가지 않고 ApiException 으로 올라와야 한다
      expect(
        () => ApiService.createPost({'title': '', 'cat': '펜션', 'region': '충북', 'headcount': '1', 'budget': '0', 'detail': ''}),
        throwsA(isA<ApiException>()),
      );
    });

    test('임시저장을 저장, 조회, 삭제할 수 있다', () async {
      await asGuest();
      expect(await ApiService.saveDraft({'title': 'e2e 임시', 'category': 'PENSION', 'region': '충북'}), isTrue);
      final draft = await ApiService.fetchDraft();
      expect(draft?['title'], 'e2e 임시');
      expect(draft?['category'], 'PENSION');
      await ApiService.deleteDraft();
      expect(await ApiService.fetchDraft(), isNull);
    });

    test('요청서 임시저장의 항목별 값이 내용 칸에 그대로 보관된다', () async {
      await asGuest();
      const content = '{"date":"2026-12-01T00:00:00.000","people":20,"room":"풀빌라","_note":"늦은 체크아웃"}';
      expect(await ApiService.saveDraft({
        'title': '20명 펜션 찾아요', 'content': content, 'region': '충북', 'startDate': '2026-12-01', 'endDate': '2026-12-01',
        'headcount': 20, 'budget': 1000000, 'category': 'PENSION',
      }), isTrue);
      expect((await ApiService.fetchDraft())?['content'], content);
      await ApiService.deleteDraft();
    });

    test('요청글을 수정하면 목록에도 반영된다', () async {
      await asGuest();
      final before = await ApiService.fetchPostForEdit(postId);
      await ApiService.updatePost(postId, PostEditData(
        title: '${before.title} 수정', content: before.content, region: before.region, startDate: before.startDate,
        endDate: before.endDate, headcount: before.headcount, budget: before.budget, category: before.category,
      ));
      expect((await ApiService.fetchPosts()).firstWhere((p) => p.id == postId).title, '${before.title} 수정');
    });

    test('호스트가 견적을 보내고 게스트가 수락하면 채팅방과 예약이 만들어진다', () async {
      await asHost();
      await ApiService.createQuote(postId: postId, price: 900000, description: 'e2e 제안');
      final mine = (await ApiService.fetchMyQuotes()).firstWhere((q) => '${q['postId']}' == postId);

      // 수락 전이면 금액을 고칠 수 있고, 같은 글에 두 번 보내면 서버가 이유를 알려준다
      await ApiService.updateQuote(quoteId: '${mine['quoteId']}', price: 800000, description: 'e2e 제안');
      await expectLater(
        ApiService.createQuote(postId: postId, price: 1, description: '중복'),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('이미'))),
      );

      await asGuest();
      final post = (await ApiService.fetchPosts()).firstWhere((p) => p.id == postId);
      expect(post.bids, hasLength(1));
      expect(post.bids.first.price, contains('800,000'));
      expect(post.bids.first.hostId, isNotNull); // 호스트가 자기 견적을 알아보는 값
      quoteId = post.bids.first.id;

      await ApiService.acceptQuote(quoteId);

      final rooms = await ApiService.fetchChatRooms();
      final room = rooms.firstWhere((r) => r.quoteId == quoteId);
      chatRoomId = room.id;
      expect(room.quoteStatus, 'ACCEPTED');
      await ApiService.sendMessage(room.id, '안녕하세요 e2e');
      final messages = await ApiService.fetchMessages(room.id);
      expect(messages.last['text'], '안녕하세요 e2e');
      expect(messages.last['isMe'], isTrue);

      // 홈 "진행 중" 카드가 쓰는 값: 견적 수락 예약에는 quoteId, postId 가 있어야 한다
      final reservations = await ApiService.fetchMyReservations();
      final res = reservations.firstWhere((r) => '${r['quoteId']}' == quoteId);
      expect('${res['postId']}', postId);
      expect(res['paymentStatus'], 'PENDING');
    });

    test('즉시 예약 후 결제 준비 → 승인으로 결제완료, 예약확정이 된다', () async {
      await asGuest();
      final id = await ApiService.createReservation(
        optionId: optionId,
        startDate: tomorrow,
        endDate: tomorrow.add(const Duration(days: 1)),
        headcount: 10,
      );
      expect(id, isNotNull);
      reservationId = id;

      // 화면 금액이 달라도 서버가 확정한 금액을 돌려준다
      final prepare = await ApiService.preparePayment(
        reservationId: reservationId, method: PayMethod.card, amount: 1, cardCompany: '신한', installment: 3);
      expect(prepare.paymentId, startsWith('pay_'));
      expect(prepare.amount, 300000);
      expect(prepare.orderName, contains('e2e 펜션'));
      if (prepare.pgProvider != null) {
        // 실제 결제창(토스) 승인 키가 있어야 승인할 수 있다. 준비 단계까지만 확인하고 건너뛴다.
        // ignore: avoid_print
        print('건너뜀: 서버 PG가 ${prepare.pgProvider}라 결제 승인 이후는 실제 결제가 필요해요');
        return;
      }

      final receipt = await ApiService.confirmPayment(
        reservationId: reservationId, prepare: prepare, method: PayMethod.card);
      expect(receipt.method, PayMethod.card);
      expect(receipt.methodDetail, '신한카드 · 3개월');
      expect(receipt.amount, 300000);
      expect(receipt.reservationId, reservationId);

      final mine = await ApiService.fetchMyReservations();
      final res = mine.firstWhere((r) => '${r['reservationId']}' == reservationId);
      expect(res['paymentStatus'], 'PAID');
      expect(res['reservationStatus'], 'CONFIRMED');
      paid = true;

      // 이미 결제된 예약을 다시 결제하면 서버 메시지가 PaymentException 으로 올라온다
      expect(
        () => ApiService.preparePayment(reservationId: reservationId, method: PayMethod.card, amount: 300000),
        throwsA(isA<PaymentException>()),
      );
    });

    test('결제 후 리뷰를 작성하고 내 리뷰로 조회된다', () async {
      // ignore: avoid_print
      if (!paid) return print('건너뜀: 결제 승인을 못 해서 리뷰를 쓸 수 없어요');
      await asGuest();
      expect(await ApiService.createReview(reservationId: reservationId, rating: 5, content: 'e2e 후기'), isTrue);
      final reviews = await ApiService.fetchMyReviews();
      expect(reviews.map((r) => r['content']), contains('e2e 후기'));
    });

    test('AI 픽 매칭은 프론트 카드 형식으로 오고, 선택한 호스트에게 알림이 간다', () async {
      await asGuest();
      Map<String, dynamic> conditions(DateTime date) => {
            'date': date,
            'nights': '1박',
            'people': 20,
            'budget': 100,
            'region': '청주·충북 근교',
            'bbq': true,
          };

      // 앞 테스트에서 이 펜션 옵션을 tomorrow 에 이미 예약했으므로, 같은 날짜 요청에는 추천에서 빠져야 한다
      final booked = await ApiService.fetchAiMatches(query: '충북 청주 펜션 20명 1박 바비큐', category: '펜션', conditions: conditions(tomorrow));
      expect(booked!.map((i) => i.serviceId), isNot(contains(serviceId)), reason: '예약된 날짜에는 이용 불가');

      final items = await ApiService.fetchAiMatches(
        query: '충북 청주 펜션 20명 1박 바비큐',
        category: '펜션',
        conditions: conditions(tomorrow.add(const Duration(days: 40))),
      );
      expect(items, isNotNull);
      final mine = items!.firstWhere((i) => i.serviceId == serviceId, orElse: () => throw 'AI 픽 결과에 방금 등록한 펜션이 없어요');
      expect(mine.category, '펜션');
      expect(mine.priceLabel, startsWith('1박 '));
      expect(mine.score, inInclusiveRange(0, 1));
      expect(items.every((i) => i.category == '펜션'), isTrue, reason: '지정한 카테고리만 추천');

      // 카드에 보여줄 "조건 N% 일치"와 일치/빠진 키워드
      expect(mine.matchPercent, isNotNull);
      expect(mine.matchPercent, inInclusiveRange(1, 100));
      expect(mine.matched, contains('펜션'));
      expect(mine.matched.length + mine.missed.length, greaterThanOrEqualTo(3));
      expect(mine.missed.any((k) => k.contains('바')), isTrue, reason: '소개글에 바비큐가 없으니 빠진 키워드로 나와야 함');

      // 다른 지역으로 찾으면 이 서비스(충북 청주)는 결과에서 빠진다 ("가평으로 찾는데 청주가 나오던" 문제)
      final otherRegion = await ApiService.fetchAiMatches(
          query: '경기도 펜션', category: '펜션', conditions: {'region': '경기'});
      expect(otherRegion!.map((i) => i.serviceId), isNot(contains(serviceId)));

      final sent = await ApiService.sendAiPickNotifications(
        query: '충북 청주 펜션 20명', category: '펜션', conditions: {'people': 20}, serviceIds: [serviceId]);
      expect(sent, 1);

      await asHost();
      final notifs = await ApiService.fetchNotifications();
      final aiPick = notifs.where((n) => n.kind == 'AI_PICK_REQUEST').toList();
      expect(aiPick, isNotEmpty);
      expect(aiPick.first.title, contains('기다려요'));
      expect(aiPick.first.isRead, isFalse);
      await ApiService.markNotifRead(aiPick.first.id);
      final after = await ApiService.fetchNotifications();
      expect(after.firstWhere((n) => n.id == aiPick.first.id).isRead, isTrue);
    });

    test('호스트에게 결제 완료, 견적 수락 알림이 쌓인다', () async {
      await asHost();
      final kinds = (await ApiService.fetchNotifications()).map((n) => n.kind).toSet();
      expect(kinds, containsAll(['QUOTE_ACCEPTED', if (paid) 'RESERVATION_CONFIRMED']));
      final reservations = await ApiService.fetchHostReservations();
      expect(reservations.map((r) => '${r['reservationId']}'), contains(reservationId));
    });

    test('찜 추가, 조회, 해제', () async {
      await asGuest();
      await ApiService.addWish(serviceId);
      await ApiService.addPostWish(postId);
      expect(await ApiService.fetchMyWishServiceIds(), contains(serviceId));
      expect(await ApiService.fetchMyWishPostIds(), contains(postId));
      await ApiService.removeWish(serviceId);
      await ApiService.removePostWish(postId);
      expect(await ApiService.fetchMyWishServiceIds(), isNot(contains(serviceId)));
    });

    test('실시간 알림: 소켓을 구독 중인 호스트에게 AI 픽 알림이 바로 도착한다 (프론트 소켓 코드 그대로)', () async {
      await asHost();
      final socket = ChatSocketService(); // 앱이 쓰는 STOMP 클라이언트 — CONNECT 때 현재 로그인 토큰을 보낸다
      addTearDown(socket.dispose);
      expect(await socket.connect(), isTrue, reason: '소켓 연결(JWT 인증)');
      final received = Completer<Map<String, dynamic>>();
      socket.subscribe('/user/queue/notifications', (m) {
        if (!received.isCompleted) received.complete(m);
      });
      await Future.delayed(const Duration(milliseconds: 500)); // 서버가 구독을 등록할 시간

      await asGuest();
      expect(await ApiService.sendAiPickNotifications(query: '소켓 확인', category: '펜션', conditions: {}, serviceIds: [serviceId]), 1);

      final m = await received.future.timeout(const Duration(seconds: 5), onTimeout: () => throw '실시간 알림이 5초 안에 오지 않았어요');
      expect(m['type'], 'AI_PICK_REQUEST');
      final item = ApiService.notifFromServer(m); // 앱이 알림 JSON 을 읽는 코드
      expect(item.kind, 'AI_PICK_REQUEST');
      expect(item.isRead, isFalse);
      expect(item.body, isNotEmpty);
    });

    test('호스트가 예약을 확정하고 게스트가 다른 예약을 취소한다', () async {
      await asGuest();
      final start = tomorrow.add(const Duration(days: 80));
      final toConfirm = await ApiService.createReservation(
          optionId: optionId, startDate: start, endDate: start.add(const Duration(days: 1)), headcount: 5);
      final toCancel = await ApiService.createReservation(
          optionId: optionId, startDate: start.add(const Duration(days: 10)), endDate: start.add(const Duration(days: 11)), headcount: 5);
      expect(toConfirm, isNotNull);
      expect(toCancel, isNotNull);

      await asHost();
      expect((await ApiService.fetchHostReservations()).map((r) => '${r['reservationId']}'), containsAll([toConfirm, toCancel]));
      expect(await ApiService.confirmReservation(toConfirm), isTrue);

      await asGuest();
      await ApiService.cancelReservation(toCancel, reason: '일정 변경');
      final mine = await ApiService.fetchMyReservations();
      expect(mine.firstWhere((r) => '${r['reservationId']}' == toConfirm)['reservationStatus'], 'CONFIRMED');
      final cancelled = mine.firstWhere((r) => '${r['reservationId']}' == toCancel);
      expect(cancelled['reservationStatus'], 'CANCELLED');
      expect(cancelled['cancelReason'], '일정 변경');
    });

    test('게스트가 견적을 거절하면 호스트의 내 견적에 거절로 보인다', () async {
      await asGuest();
      final post = await ApiService.createPost({'title': 'e2e 거절 요청', 'cat': '식당', 'region': '충북', 'headcount': '30', 'budget': '0', 'detail': ''});
      await asHost();
      await ApiService.createQuote(postId: post.id, price: 700000, description: '거절될 제안');
      await asGuest();
      final bid = (await ApiService.fetchPosts()).firstWhere((p) => p.id == post.id).bids.first;
      await ApiService.rejectQuote(bid.id);
      // 손님 쪽: 거절한 제안은 목록에서 빠지고, 그 사장님은 추천에서 뺄 근거가 남는다 (11/8, Q148·Q150)
      final again = (await ApiService.fetchPosts()).firstWhere((p) => p.id == post.id);
      expect(again.bids, isEmpty);
      expect(myRejectedHostIds, contains(bid.hostId));
      await asHost();
      // 거절 확인 창의 "사장님께 거절 알림이 가요"가 맞는지
      final notifs = await ApiService.fetchNotifications();
      expect(notifs.any((n) => n.kind == 'QUOTE_REJECTED' && n.body.contains('e2e 거절 요청')), isTrue,
          reason: '사장님 알림: ${notifs.take(5).map((n) => '${n.kind} ${n.body}').join(' / ')}');
      final mine = await ApiService.fetchMyQuotes();
      expect(mine.firstWhere((q) => '${q['quoteId']}' == bid.id)['status'], 'REJECTED');
      // 사장님 화면이 "견적 보내기" 대신 "보낸 견적이 거절됐어요"를 보이는 근거 (11/8, qa_backlog Q117)
      await ApiService.fetchPosts();
      expect(myRejectedQuotePosts, contains(post.id));
    });

    test('손님이 받는 제안 도착 알림 본문은 요청·제안 표현으로 바뀐다 (서버 문구가 앱 예상과 같은지)', () async {
      await asGuest();
      final post = await ApiService.createPost({'title': 'e2e 알림 문구', 'cat': '식당', 'region': '충북', 'headcount': '10', 'budget': '0', 'detail': ''});
      await asHost();
      await ApiService.createQuote(postId: post.id, price: 300000, description: '알림 문구 확인');
      await asGuest();
      final n = (await ApiService.fetchNotifications()).firstWhere((x) => x.kind == 'QUOTE_RECEIVED' && x.body.contains('e2e 알림 문구'));
      // 서버 문구가 바뀌면 원문 그대로 보인다 — 그때는 guestFriendlyNotifBody의 패턴을 새 문구에 맞춘다
      expect(n.body, contains('요청에 제안을 보냈어요'), reason: '서버 원문: ${n.body}');
    });

    test('호스트가 서비스를 수정하고, 옵션과 서비스를 삭제한다 (예약이 있는 서비스는 삭제되지 않는다)', () async {
      await asHost();
      expect(await ApiService.updateService(serviceId: restaurantId, title: 'e2e 식당 수정', description: '수정', region: '충북 충주', categoryLabel: '식당'), isTrue);
      var svc = (await ApiService.fetchMyServices()).firstWhere((s) => s.id == restaurantId);
      expect(svc.title, 'e2e 식당 수정');
      expect(svc.location, '충북 충주');

      final extra = await ApiService.addServiceOption(serviceId: restaurantId, name: '추가', description: '', price: 1000, capacity: 5);
      expect(extra, isNotNull);
      expect(await ApiService.deleteServiceOption(serviceId: restaurantId, optionId: extra), isTrue);
      expect(await ApiService.deleteService(restaurantId), isTrue);
      expect((await ApiService.fetchMyServices()).map((s) => s.id), isNot(contains(restaurantId)));

      // 예약이 있는 펜션은 삭제할 수 없다
      await expectLater(ApiService.deleteService(serviceId), throwsA(isA<ApiException>()));
    });

    test('서비스 이미지를 올리면 주소가 내려오고 실제로 내려받을 수 있다', () async {
      await asHost();
      // 1x1 투명 PNG
      final png = Uint8List.fromList(base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg=='));
      // XFile.fromData 는 테스트(VM)에서 파일 이름이 비어 서버가 확장자로 거부하므로, 실제 .png 파일을 만들어 쓴다
      final dir = Directory.systemTemp.createTempSync('e2e');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = XFile((File('${dir.path}/e2e.png')..writeAsBytesSync(png)).path);
      expect(await ApiService.addServiceImages(serviceId, [file]), isNotEmpty);
      final svc = (await ApiService.fetchMyServices()).firstWhere((s) => s.id == serviceId);
      expect(svc.imageUrl, isNotNull);
      final res = await http.get(Uri.parse(svc.imageUrl!));
      expect(res.statusCode, 200);
      expect(res.bodyBytes.length, png.length);
    });

    test('채팅 실시간: 방을 열어 둔 상대와 개인 큐 양쪽으로 메시지가 바로 도착한다 (프론트 소켓 코드 그대로)', () async {
      await asHost();
      final socket = ChatSocketService();
      addTearDown(socket.dispose);
      expect(await socket.connect(), isTrue);
      final inRoom = Completer<Map<String, dynamic>>();
      final inQueue = Completer<Map<String, dynamic>>();
      socket.subscribe('/topic/chatrooms/$chatRoomId', (m) {
        if (!inRoom.isCompleted) inRoom.complete(m);
      });
      socket.subscribe('/user/queue/messages', (m) {
        if (!inQueue.isCompleted) inQueue.complete(m);
      });
      await Future.delayed(const Duration(milliseconds: 500));

      await asGuest();
      await ApiService.sendMessage(chatRoomId, '실시간 확인 $stamp');
      final a = await inRoom.future.timeout(const Duration(seconds: 5), onTimeout: () => throw '채팅방 구독으로 메시지가 오지 않았어요');
      final b = await inQueue.future.timeout(const Duration(seconds: 5), onTimeout: () => throw '개인 큐로 메시지가 오지 않았어요');
      expect(a['content'], '실시간 확인 $stamp');
      expect(b['content'], '실시간 확인 $stamp');
      expect(a['senderId'], UserSession.instance.userId);
    });

    test('홈 화면이 한 번에 부르는 목록 조회가 충분히 빠르다 (게시글마다 견적, 서비스마다 리뷰를 따로 조회하는 구조)', () async {
      await asGuest();
      final watch = Stopwatch()..start();
      final results = await Future.wait([
        ApiService.fetchPosts(),
        ApiService.fetchServices(),
        ApiService.fetchMyWishServiceIds(),
        ApiService.fetchMyWishPostIds(),
        ApiService.fetchNotifications(),
      ]);
      watch.stop();
      final posts = (results[0] as List).length;
      final services = (results[1] as List).length;
      // ignore: avoid_print
      print('홈 로딩: 게시글 $posts개 + 서비스 $services개 → ${watch.elapsedMilliseconds}ms (요청 약 ${1 + posts + 1 + services + 3}회)');
      expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
    });

    test('채팅 구독 권한: 채팅방 참여자가 아닌 사용자는 그 방의 실시간 메시지를 받지 못한다', () async {
      // 보고된 문제: 제3의 사용자가 남의 채팅방 주소(/topic/chatrooms/{번호})를 구독하면 메시지가 그대로 도착했다
      expect(await _signUp('외부인', 'e2e-outsider-$stamp@test.com', password), isTrue);
      final socket = ChatSocketService();
      addTearDown(socket.dispose);
      expect(await socket.connect(), isTrue, reason: '로그인한 사용자는 연결 자체는 된다');
      final got = Completer<String>();
      socket.subscribe('/topic/chatrooms/$chatRoomId', (m) {
        if (!got.isCompleted) got.complete('${m['content']}');
      });
      await Future.delayed(const Duration(milliseconds: 500));

      await asGuest();
      await ApiService.sendMessage(chatRoomId, '비밀 대화 $stamp');

      final result = await got.future.timeout(const Duration(seconds: 4), onTimeout: () => 'NOT_RECEIVED');
      expect(result, 'NOT_RECEIVED', reason: '참여자가 아닌 사용자에게 메시지가 새면 안 된다');
    });

    test('로그인하면 리프레시 토큰과 만료 시각을 받고, 만료가 가까우면 요청 전에 미리 갱신한다', () async {
      await asGuest();
      final session = UserSession.instance;
      expect(session.refreshToken, isNotEmpty);
      expect(session.accessExpiresAt!.isAfter(DateTime.now().add(const Duration(minutes: 20))), isTrue,
          reason: '액세스 토큰은 약 30분');

      final oldToken = session.token;
      final oldRefresh = session.refreshToken;
      session.accessExpiresAt = DateTime.now().subtract(const Duration(seconds: 1)); // 만료된 것처럼

      expect((await ApiService.fetchMe())['email'], guestEmail); // 요청은 그대로 성공한다
      expect(session.token, isNot(oldToken), reason: '미리 갱신했다');
      expect(session.refreshToken, isNot(oldRefresh), reason: '리프레시 토큰은 쓸 때마다 새 것으로 교체된다');
    });

    test('액세스 토큰이 만료돼 401이 와도 자동으로 갱신하고 같은 요청을 다시 보낸다', () async {
      await asGuest();
      final session = UserSession.instance;
      final oldRefresh = session.refreshToken;
      session.token = 'expired-or-invalid-token'; // 서버가 401을 줄 토큰 (만료 시각은 모르는 상태)
      session.accessExpiresAt = null;

      expect((await ApiService.fetchMe())['email'], guestEmail);
      expect(session.token, isNot('expired-or-invalid-token'));
      expect(session.refreshToken, isNot(oldRefresh));
    });

    test('리프레시 토큰까지 거부되면 세션을 지우고 로그인 화면으로 보낸다', () async {
      await asGuest();
      var expiredCallbackCalled = false;
      ApiService.onSessionExpired = () => expiredCallbackCalled = true;
      addTearDown(() => ApiService.onSessionExpired = null);
      UserSession.instance.token = 'expired-or-invalid-token';
      UserSession.instance.accessExpiresAt = null;
      UserSession.instance.refreshToken = 'bogus-refresh-token';

      await expectLater(ApiService.fetchMe(), throwsA(isA<ApiException>()));

      expect(expiredCallbackCalled, isTrue);
      expect(UserSession.instance.token, isNull);
      expect(UserSession.instance.refreshToken, isNull);
    });

    test('로그아웃하면 세션이 지워지고 서버에서도 토큰이 폐기된다', () async {
      await asGuest();
      final refreshToken = UserSession.instance.refreshToken!;
      final accessToken = UserSession.instance.token!;

      await ApiService.logout();

      expect(UserSession.instance.token, isNull);
      Future<int> serverStatus(String path, Map<String, String> headers, [Object? body]) async =>
          (await http.post(Uri.parse('$_apiBase$path'),
                  headers: {'Content-Type': 'application/json', ...headers}, body: body))
              .statusCode;
      expect(await serverStatus('/auth/refresh', {}, jsonEncode({'refreshToken': refreshToken})), 401,
          reason: '폐기된 리프레시 토큰은 쓸 수 없다');
      final me = await http.get(Uri.parse('$_apiBase/users/me'), headers: {'Authorization': 'Bearer $accessToken'});
      expect(me.statusCode, 401, reason: '로그아웃한 액세스 토큰도 만료 전에 바로 막힌다');
    });

    test('로그인에 계속 실패하면 잠시 잠기고, 없는 이메일과 틀린 비밀번호는 같은 안내를 준다', () async {
      final lockEmail = 'e2e-lock-$stamp@test.com';
      expect(await _signUp('잠금테스트', lockEmail, password), isTrue);

      expect(await _login(lockEmail, 'wrong-password'), isFalse);
      final wrongPasswordMessage = ApiService.lastAuthError;
      expect(await _login('e2e-nobody-$stamp@test.com', 'wrong-password'), isFalse);
      expect(ApiService.lastAuthError, wrongPasswordMessage, reason: '가입 여부가 드러나면 안 된다');
      expect(wrongPasswordMessage, contains('이메일 또는 비밀번호'));

      for (var i = 0; i < 4; i++) {
        await _login(lockEmail, 'wrong-password');
      }
      expect(await _login(lockEmail, password), isFalse, reason: '실패가 쌓이면 맞는 비밀번호도 잠시 막힌다');
      expect(ApiService.lastAuthError, contains('너무 많아요'));
    });

    test('내 정보 수정, 알림 설정, 비밀번호 변경', () async {
      await asGuest();
      expect(await ApiService.updateProfile(name: '게스트2', phone: '010-0000-0000'), isTrue);
      expect((await ApiService.fetchMe())['name'], '게스트2');
      // 앱이 번호를 모르는 상태로 이름만 저장해도 서버의 번호가 지워지면 안 된다
      expect(await ApiService.updateProfile(name: '게스트3', phone: ''), isTrue);
      expect((await ApiService.fetchMe())['phone'], '010-0000-0000');
      await ApiService.updateNotificationsEnabled(false);
      expect(await ApiService.fetchNotificationsEnabled(), isFalse);
      await ApiService.updateNotificationsEnabled(true);
      final tokenBefore = UserSession.instance.refreshToken;
      await ApiService.changePassword(currentPassword: password, newPassword: 'password456');
      // 비밀번호를 바꾸면 이전 토큰은 모두 폐기되고, 이 기기는 응답으로 받은 새 토큰으로 계속 쓴다
      expect(UserSession.instance.refreshToken, isNot(tokenBefore));
      expect((await ApiService.fetchMe())['email'], guestEmail);
      expect(await _login(guestEmail, 'password456'), isTrue);
    });
  });
}
