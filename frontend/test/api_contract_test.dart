// 백엔드 응답 형식 검사 — docs/frontend-handoff-2026-11.md의 예시 JSON을 그대로 넣어 파싱을 확인한다.
// 서버가 꺼져 있어도 형식이 어긋나는 것을 잡기 위한 테스트.
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/models.dart';
import 'package:space_hub/services/api_service.dart';

void main() {
  final serviceJson = <String, dynamic>{
    'serviceId': 12,
    'hostId': 7,
    'hostName': '홍길동',
    'title': '가평 숲속 펜션',
    'description': '설명',
    'region': '경기 가평',
    'category': 'PENSION',
    'imageUrl': 'https://x/a.png',
    'images': [
      {'imageId': 31, 'url': 'https://x/a.png', 'sortOrder': 0},
      {'imageId': 32, 'url': 'https://x/b.png', 'sortOrder': 1},
    ],
    'options': [
      {
        'optionId': 5, 'name': '큰방 (복층)', 'description': '...', 'price': 250000, 'capacity': 20,
        'baseCapacity': 12, 'amenities': ['바비큐', '주차'],
        'imageUrl': 'https://x/c.png',
        'images': [{'imageId': 51, 'url': 'https://x/c.png', 'sortOrder': 0}],
      },
      {'optionId': 6, 'name': '작은방', 'description': null, 'price': 100000, 'capacity': 6, 'baseCapacity': null, 'amenities': <String>[], 'imageUrl': null, 'images': <dynamic>[]},
    ],
    'averageRating': 4.6,
  };

  test('서비스 응답: 사진 목록·옵션 필드를 읽는다', () {
    final s = ApiService.serviceFromJson(serviceJson, const []);
    expect(s.id, '12');
    expect(s.images.map((i) => i.id), ['31', '32']);
    expect(s.imageUrl, 'https://x/a.png');
    expect(s.options.first.baseCapacity, 12);
    expect(s.options.first.amenities, ['바비큐', '주차']);
    expect(s.options.first.images.single.id, '51');
    expect(s.options.last.baseCapacity, isNull);
    expect(s.options.last.images, isEmpty);
    expect(s.price, '₩100,000~');
    expect(s.highlights, ['바비큐', '주차']);
  });

  test('평점은 호스트 전체 averageRating이 아니라 서비스 리뷰로 계산한다', () {
    final empty = ApiService.serviceFromJson(serviceJson, const []);
    expect(empty.score, '0.0');
    expect(empty.reviewCount, '0');

    final reviews = [
      ApiService.reviewFromJson({'reviewId': 1, 'guestName': '가', 'rating': 5, 'content': '좋아요', 'createdAt': '2026-11-01T10:00:00'}),
      ApiService.reviewFromJson({'reviewId': 2, 'guestName': '나', 'rating': 4, 'content': null, 'createdAt': '2026-11-02T10:00:00'}),
    ];
    final s = ApiService.serviceFromJson(serviceJson, reviews);
    expect(s.score, '4.5');
    expect(s.reviewCount, '2');
    expect(reviews.first.date, '2026.11.01');
  });

  test('옵션 상세 응답: 가격 단위·예약된 기간·다른 옵션을 읽는다', () {
    final d = ApiService.optionDetailFromJson({
      'optionId': 5, 'name': '큰방 (복층)', 'description': '...',
      'price': 250000, 'priceUnit': '1박', 'capacity': 20, 'baseCapacity': 12,
      'amenities': ['바비큐', '주차'],
      'imageUrl': '...', 'images': [{'imageId': 51, 'url': '...', 'sortOrder': 0}],
      'service': {'serviceId': 12, 'title': '...', 'category': 'PENSION', 'categoryLabel': '펜션'},
      'bookedPeriods': [{'startDate': '2026-12-20', 'endDate': '2026-12-21'}],
      'otherOptions': [{'optionId': 6, 'name': '작은방', 'price': 300000, 'capacity': 6, 'imageUrl': '...'}],
    });
    expect(d.priceUnit, '1박');
    expect(d.option.baseCapacity, 12);
    expect(d.otherOptions.single.id, '6');
    expect(d.isBooked(DateTime(2026, 12, 20)), isTrue);
    expect(d.isBooked(DateTime(2026, 12, 21, 15, 30)), isTrue); // 시각이 있어도 날짜로 비교
    expect(d.isBooked(DateTime(2026, 12, 22)), isFalse); // 퇴실일은 비어 있다
    expect(d.isBooked(DateTime(2026, 12, 19)), isFalse);
  });

  test('알림 응답: 이동 대상을 읽고, 없으면 null', () {
    final n = ApiService.notifFromServer({'notificationId': 31, 'type': 'QUOTE_RECEIVED', 'message': 'm', 'isRead': false, 'createdAt': '2026-11-03T14:20:00', 'targetType': 'POST', 'targetId': 3});
    expect(n.targetType, 'POST');
    expect(n.targetId, '3');
    final old = ApiService.notifFromServer({'notificationId': 1, 'type': 'AI_PICK_REQUEST', 'message': 'm', 'isRead': true, 'createdAt': '2026-11-03T14:20:00', 'targetType': null, 'targetId': null});
    expect(old.targetId, isNull);
  });

  // QuoteService.createQuote의 문구 그대로 — 손님에게는 요청·제안 표현으로 보여준다
  test('제안 도착 알림 본문은 손님 표현으로, 모르는 모양은 원문 그대로', () {
    final n = ApiService.notifFromServer({
      'notificationId': 7, 'type': 'QUOTE_RECEIVED', 'isRead': false, 'createdAt': '2026-11-08T10:00:00', 'targetType': 'POST', 'targetId': 3,
      'message': "대청호스테이님이 '경영학과 MT 30명 펜션 찾아요' 게시글에 견적을 보냈습니다. 채팅으로 조건을 조율해보세요.",
    });
    expect(n.body, "대청호스테이님이 '경영학과 MT 30명 펜션 찾아요' 요청에 제안을 보냈어요. 채팅으로 조건을 조율해보세요");
    expect(ApiService.guestFriendlyNotifBody('QUOTE_RECEIVED', '새 견적이 도착했습니다.'), '새 견적이 도착했습니다.');
    // 사장님에게 가는 알림은 그대로 둔다
    expect(ApiService.guestFriendlyNotifBody('QUOTE_ACCEPTED', "'글' 게시글에 제출한 견적이 수락되었습니다."), "'글' 게시글에 제출한 견적이 수락되었습니다.");
  });

  test('환불 미리보기: 결제함·미결제·취소 불가', () {
    final paid = ApiService.refundPreviewFromJson({'reservationId': 1, 'cancellable': true, 'reason': null, 'paid': true, 'paidAmount': 100000, 'refundPercent': 70, 'refundAmount': 70000, 'daysBeforeStart': 5, 'cancelledByHost': false});
    expect(paid.refundAmount, 70000);
    expect(paid.daysBeforeStart, 5);
    final unpaid = ApiService.refundPreviewFromJson({'reservationId': 1, 'cancellable': true, 'reason': null, 'paid': false, 'paidAmount': null, 'refundPercent': null, 'refundAmount': 0, 'daysBeforeStart': 5, 'cancelledByHost': false});
    expect(unpaid.paid, isFalse);
    expect(unpaid.paidAmount, 0);
    final no = ApiService.refundPreviewFromJson({'reservationId': 1, 'cancellable': false, 'reason': '이미 취소된 예약이에요.', 'paid': false, 'paidAmount': null, 'refundPercent': null, 'refundAmount': null, 'daysBeforeStart': null, 'cancelledByHost': false});
    expect(no.cancellable, isFalse);
    expect(no.reason, '이미 취소된 예약이에요.');
  });

  test('결제 상태 문구: 환불 상태를 결제대기로 보이지 않는다', () {
    expect(paymentStatusLabel('PAID'), '결제완료');
    expect(paymentStatusLabel('REFUNDED'), '전액 환불');
    expect(paymentStatusLabel('PARTIAL_REFUNDED'), '일부 환불');
    expect(paymentStatusLabel('PENDING'), '결제대기');
  });

  test('가격 단위는 백엔드 priceUnit과 같은 기준', () {
    expect(priceUnitOf('펜션'), '1박');
    expect(priceUnitOf('전세버스'), '1대');
    expect(priceUnitOf('식당'), '1인');
    expect(priceUnitOf('워크숍'), '1일');
    expect(priceUnitOf('파티룸'), '1일');
  });

  test('날짜 없는 예약도 일정을 표시할 수 있다', () {
    expect(reservationPeriod('2026-12-01', '2026-12-02'), '2026.12.01 — 2026.12.02');
    expect(reservationPeriod('2026-12-01', '2026-12-01'), '2026.12.01'); // 하루짜리는 날짜 하나만
    expect(reservationPeriod(null, null), '일정 협의');
  });
}
