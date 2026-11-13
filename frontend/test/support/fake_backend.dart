// 실제 백엔드 DTO와 같은 형식으로 응답하는 메모리 서버 — 앱의 실서버 경로를 화면까지 검증한다
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class FakeBackend {
  static const guestId = 1;
  static const hostId = 2;

  FakeBackend({this.asHost = false});

  /// true면 호스트 계정으로 로그인하고, 아직 견적이 없는 글에서 시작한다
  final bool asHost;

  final requests = <String>[];
  final List<String> failPaths = [];

  /// 경로별 응답 지연 — 운영 서버처럼 느린 조회(홈 목록 2초 이상)를 흉내 낸다
  final Map<String, Duration> slowPaths = {};

  /// 서버의 전체 알림 on/off — 꺼지면 서버가 모든 알림을 만들지 않는다
  bool notificationsEnabled = true;

  /// true면 액세스·리프레시 토큰이 모두 거부된다 (세션 만료)
  bool expired = false;

  /// 등록된 요청글 — 앱이 서버 ID로 다룰 수 있어야 한다
  Map<String, dynamic>? createdPost;
  Map<String, dynamic>? _paying;
  bool _wished = false;
  bool _quoteSent = false;
  bool _hostQuoteAccepted = false;
  String _hostReservationStatus = 'PENDING';

  /// 사장님이 보낸 견적을 손님이 이미 수락한 상태로 시작한다 (글은 마감, 견적 수락 알림이 와 있다)
  void markHostQuoteAccepted() {
    _quoteSent = true;
    _hostQuoteAccepted = true;
    _quote['status'] = 'ACCEPTED';
    _post['status'] = 'CLOSED';
  }

  /// 사장님이 견적을 보냈는데 손님이 답 없이 요청을 마감한 상태로 시작한다 (서버는 견적을 PENDING으로 둔다)
  void markPostClosedWithHostQuotePending() {
    _quoteSent = true;
    _post['status'] = 'CLOSED';
  }

  /// 시간이 흘러 손님의 예약 이용이 모두 끝났다 — 이용 날짜를 어제·오늘로 옮긴다 (리뷰는 이용이 끝나야 쓸 수 있다)
  void endStays() {
    for (final r in _reservations) {
      r['startDate'] = _day(-1);
      r['endDate'] = _day(0);
    }
  }

  /// 사장님이 보낸 견적을 손님이 거절한 상태로 시작한다 (글은 아직 모집 중)
  void markHostQuoteRejected() {
    _quoteSent = true;
    _quote['status'] = 'REJECTED';
  }

  String get _now => DateTime.now().toIso8601String().substring(0, 19);
  String _day(int after) => DateTime.now().add(Duration(days: after)).toIso8601String().substring(0, 10);

  final _option = <String, dynamic>{
    'optionId': 11, 'name': '단체동 1박', 'description': '바비큐장 포함', 'price': 500000, 'capacity': 30,
    'baseCapacity': 20, 'amenities': ['바비큐'], 'imageUrl': null, 'images': <dynamic>[],
  };
  late final _service = <String, dynamic>{
    'serviceId': 10, 'hostId': hostId, 'hostName': '청주 숲속펜션', 'title': '청주 숲속 펜션', 'description': '단체 전문',
    'region': '충북 청주', 'category': 'PENSION', 'imageUrl': null, 'images': <dynamic>[], 'options': [_option], 'averageRating': 4.5,
  };
  late final _post = <String, dynamic>{
    'postId': 100, 'userId': guestId, 'userName': '손님', 'title': '20명 펜션 찾아요', 'content': '바비큐 가능한 곳',
    'region': '충북 청주', 'startDate': _day(14), 'endDate': _day(15), 'headcount': 20, 'budget': 1000000,
    'category': 'PENSION', 'status': 'RECRUITING', 'createdAt': _now,
  };
  late final _quote = <String, dynamic>{
    'quoteId': 200, 'postId': 100, 'postTitle': '20명 펜션 찾아요', 'hostId': hostId, 'hostName': '청주 숲속펜션',
    'price': 800000, 'description': '바비큐장 포함이에요', 'status': 'PENDING', 'createdAt': _now, 'updatedAt': _now,
  };
  late final _room = <String, dynamic>{
    'chatroomId': 300, 'postId': 100, 'postTitle': '20명 펜션 찾아요', 'quoteId': 200, 'guestId': guestId, 'guestName': '손님',
    'hostId': hostId, 'hostName': '청주 숲속펜션', 'createdAt': _now,
  };
  final _messages = <Map<String, dynamic>>[];
  final _reservations = <Map<String, dynamic>>[];
  final _reviews = <Map<String, dynamic>>[];

  http.Response _ok(Object? data) => http.Response.bytes(utf8.encode(jsonEncode({'success': true, 'data': data})), 200, headers: {'content-type': 'application/json'});
  http.Response _error(int code, String message) => http.Response.bytes(utf8.encode(jsonEncode({'success': false, 'message': message})), code, headers: {'content-type': 'application/json'});

  Map<String, dynamic> _message(int sender, String text) => {
    'messageId': _messages.length + 1, 'chatroomId': 300, 'senderId': sender, 'senderName': sender == guestId ? '손님' : '청주 숲속펜션',
    'content': text, 'isRead': false, 'createdAt': _now,
  };

  MockClient get client => MockClient((req) async {
    final path = req.url.path.replaceFirst('/api', '');
    final key = '${req.method} $path';
    requests.add(key);
    final slow = slowPaths[path];
    if (slow != null) await Future<void>.delayed(slow);
    if (failPaths.contains(path)) return _error(500, '서버 오류가 발생했습니다.');
    final body = req.body.isEmpty ? const <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
    if (expired && path != '/users/login') return _error(401, '인증이 필요합니다.');

    switch (key) {
      case 'POST /users/login':
        if (body['password'] != 'password123') return _error(401, '이메일 또는 비밀번호가 올바르지 않습니다.');
        return _ok({'userId': asHost ? hostId : guestId, 'email': body['email'], 'name': asHost ? '청주 숲속펜션' : '손님', 'token': 'access', 'refreshToken': 'refresh', 'expiresIn': 1800});
      case 'POST /users/signup':
        if (body['email'] == 'dup@test.com') return _error(409, '이미 가입된 이메일입니다.');
        return _ok({'userId': guestId, 'email': body['email'], 'name': body['name']});
      case 'POST /wishes/10':
        _wished = true;
        return _ok({'wishId': 1, 'serviceId': 10, 'serviceTitle': _service['title'], 'postId': null, 'postTitle': null});
      case 'DELETE /wishes/10':
        _wished = false;
        return _ok(null);
      case 'POST /keyword-alerts':
        return _ok({'alertId': 7, 'keyword': body['keyword']});
      case 'POST /ai-pick/matches':
        return _ok([
          {
            'serviceId': 10, 'category': 'PENSION', 'title': _service['title'], 'region': '충북 청주', 'minPrice': 500000, 'priceUnit': '1박',
            'averageRating': 4.5, 'reviewCount': 3, 'score': 0.9, 'matchPercent': 90, 'matchedKeywords': ['바비큐'], 'missedKeywords': <String>[],
          },
        ]);
      case 'POST /ai-pick/notifications':
        return _ok({'sentCount': (body['serviceIds'] as List).length});
      case 'POST /auth/refresh':
        return _ok({'token': 'access2', 'refreshToken': 'refresh2', 'expiresIn': 1800});
      case 'GET /posts':
        return _ok([?createdPost, _post]);
      case 'GET /posts/me':
        return _ok([?createdPost, _post]);
      case 'POST /posts':
        createdPost = {
          ...body, 'postId': 101, 'userId': guestId, 'userName': '손님', 'status': 'RECRUITING', 'createdAt': _now,
        };
        return _ok(createdPost);
      case 'GET /posts/101':
        return _ok(createdPost);
      case 'PATCH /posts/101':
        createdPost!.addAll(body);
        return _ok(createdPost);
      case 'PATCH /posts/101/close':
        createdPost!['status'] = 'CLOSED';
        return _ok(createdPost);
      case 'GET /services/10/options/11':
        return _ok({..._option, 'priceUnit': '1박', 'bookedPeriods': <dynamic>[], 'otherOptions': <dynamic>[]});
      case 'POST /reservations':
        final r = {
          'reservationId': 402, 'guestId': guestId, 'guestName': '손님', 'optionId': body['optionId'], 'quoteId': null, 'postId': null,
          'optionName': _option['name'], 'serviceTitle': _service['title'], 'price': _option['price'], 'hostId': hostId, 'hostName': '청주 숲속펜션',
          'startDate': body['startDate'], 'endDate': body['endDate'], 'headcount': body['headcount'], 'reservationStatus': 'PENDING', 'paymentStatus': 'PENDING',
          'cancelReason': null, 'cancelledBy': null, 'refundAmount': null, 'refundedAt': null,
        };
        _reservations.add(r);
        return _ok(r);
      case 'GET /reservations/402/refund-preview':
        return _ok({'cancellable': true, 'reason': null, 'paid': true, 'paidAmount': 500000, 'refundPercent': 100, 'refundAmount': 500000, 'daysBeforeStart': 10, 'cancelledByHost': false});
      case 'PATCH /reservations/402/cancel':
        _reservations.last
          ..['reservationStatus'] = 'CANCELLED'
          ..['paymentStatus'] = 'REFUNDED'
          ..['refundAmount'] = 500000;
        return _ok(_reservations.last);
      case 'GET /posts/100':
        return _ok(_post);
      case 'GET /quotes':
        final hasQuote = !asHost || _quoteSent;
        return _ok(req.url.queryParameters['postId'] == '100' && hasQuote ? [_quote] : <dynamic>[]);
      case 'POST /quotes':
        _quoteSent = true;
        _quote['price'] = body['price'];
        _quote['description'] = body['description'];
        return _ok(_quote);
      case 'PATCH /quotes/200':
        _quote['price'] = body['price'];
        _quote['description'] = body['description'];
        return _ok(_quote);
      case 'GET /quotes/me':
        return _ok(_quoteSent ? [_quote] : <dynamic>[]);
      case 'GET /services/me':
        return _ok(asHost ? [_service] : <dynamic>[]);
      case 'GET /reservations/host/me':
        return _ok(asHost
            ? [
                // 손님이 견적을 수락해 생긴 예약 — 서버는 요청 제목을 서비스·옵션 자리 둘 다에 준다
                if (_hostQuoteAccepted)
                  {
                    'reservationId': 400, 'guestId': guestId, 'guestName': '손님', 'optionId': null, 'quoteId': 200, 'postId': 100,
                    'optionName': _post['title'], 'serviceTitle': _post['title'], 'price': _quote['price'], 'hostId': hostId, 'hostName': '청주 숲속펜션',
                    'startDate': _post['startDate'], 'endDate': _post['endDate'], 'headcount': 20, 'reservationStatus': 'CONFIRMED', 'paymentStatus': 'PENDING',
                    'cancelReason': null, 'cancelledBy': null, 'refundAmount': null, 'refundedAt': null,
                  },
                {
                  'reservationId': 401, 'guestId': guestId, 'guestName': '손님', 'optionId': 11, 'quoteId': null, 'postId': null,
                  'optionName': '단체동 1박', 'serviceTitle': '청주 숲속 펜션', 'price': 500000, 'hostId': hostId, 'hostName': '청주 숲속펜션',
                  'startDate': _day(10), 'endDate': _day(11), 'headcount': 24, 'reservationStatus': _hostReservationStatus, 'paymentStatus': 'PAID',
                  'cancelReason': null, 'cancelledBy': null, 'refundAmount': null, 'refundedAt': null,
                },
              ]
            : <dynamic>[]);
      case 'PATCH /reservations/401/confirm':
        _hostReservationStatus = 'CONFIRMED';
        return _ok(null);
      case 'PATCH /quotes/200/reject':
        _quote['status'] = 'REJECTED';
        return _ok(_quote);
      case 'PATCH /quotes/200/accept':
        _quote['status'] = 'ACCEPTED';
        _post['status'] = 'CLOSED';
        _reservations.add({
          'reservationId': 400, 'guestId': guestId, 'guestName': '손님', 'optionId': null, 'quoteId': 200, 'postId': 100,
          'optionName': _post['title'], 'serviceTitle': '20명 펜션 찾아요', 'price': _quote['price'], 'hostId': hostId, 'hostName': '청주 숲속펜션',
          'startDate': _post['startDate'], 'endDate': _post['endDate'], 'headcount': 20, 'reservationStatus': 'CONFIRMED', 'paymentStatus': 'PENDING',
          'cancelReason': null, 'cancelledBy': null, 'refundAmount': null, 'refundedAt': null,
        });
        return _ok(_quote);
      case 'GET /services':
        return _ok([_service]);
      case 'GET /reviews/service/10':
        return _ok(<dynamic>[]);
      case 'GET /wishes/me':
        return _ok(_wished ? [{'wishId': 1, 'serviceId': 10, 'serviceTitle': _service['title'], 'postId': null, 'postTitle': null}] : <dynamic>[]);
      case 'GET /keyword-alerts':
        return _ok(<dynamic>[]);
      case 'GET /notifications':
        return _ok([
          {'notificationId': 1, 'type': 'QUOTE_RECEIVED', 'message': '새 견적이 도착했습니다.', 'isRead': false, 'createdAt': _now, 'targetType': 'POST', 'targetId': 100},
          // 서버의 AI 픽 알림은 이동 대상이 없다 (AiPickService.notifyHosts)
          if (asHost) {'notificationId': 2, 'type': 'AI_PICK_REQUEST', 'message': "'청주 숲속 펜션' 서비스에 AI 픽 요청이 도착했어요.", 'isRead': false, 'createdAt': _now, 'targetType': null, 'targetId': null},
          // 서버의 견적 수락 알림은 요청글을 대상으로 한다 (QuoteService.acceptQuote)
          if (_hostQuoteAccepted) {'notificationId': 3, 'type': 'QUOTE_ACCEPTED', 'message': "'20명 펜션 찾아요' 게시글에 제출한 견적이 수락되었습니다.", 'isRead': false, 'createdAt': _now, 'targetType': 'POST', 'targetId': 100},
        ]);
      case 'GET /chatrooms':
        return _ok(!asHost || _quoteSent ? [_room] : <dynamic>[]);
      case 'GET /chatrooms/300/messages':
        return _ok(_messages);
      case 'POST /chatrooms/300/messages':
        final m = _message(guestId, body['content'] as String);
        _messages.add(m);
        return _ok(m);
      case 'GET /reservations/me':
        return _ok(_reservations);
      case 'GET /users/me':
        return _ok({'userId': guestId, 'email': 'guest@test.com', 'name': '손님', 'phone': '010-2222-3333', 'notificationsEnabled': notificationsEnabled});
      case 'PATCH /users/me/notification-setting':
        notificationsEnabled = body['enabled'] as bool;
        return _ok(null);
      case 'GET /post-drafts/me':
        return _ok(null);
      case 'POST /payments/prepare':
        _paying = _reservations.firstWhere((r) => '${r['reservationId']}' == '${body['reservationId']}');
        return _ok({'paymentId': 'order_1', 'amount': _paying!['price'], 'orderName': _paying!['optionName'], 'pgProvider': null, 'clientKey': null, 'customerKey': null});
      case 'POST /payments/confirm':
        _paying!['paymentStatus'] = 'PAID';
        _paying!['reservationStatus'] = 'CONFIRMED';
        return _ok({'paymentId': 'order_1', 'reservationId': _paying!['reservationId'], 'method': 'KAKAOPAY', 'methodDetail': null, 'amount': _paying!['price'], 'approvedAt': _now});
      case 'GET /reviews/me':
        return _ok(_reviews);
      case 'POST /reviews':
        final r = {
          'reviewId': 500, 'guestId': guestId, 'guestName': '손님', 'hostId': hostId, 'hostName': '청주 숲속펜션', 'reservationId': body['reservationId'],
          'serviceId': null, 'serviceTitle': null, 'rating': body['rating'], 'content': body['content'], 'createdAt': _now,
        };
        _reviews.add(r);
        return _ok(r);
    }
    return _error(404, '찾을 수 없습니다: $key');
  });
}
