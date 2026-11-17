import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import '../core/theme.dart';
import 'reverse_data.dart' show acceptsBids;

// ── RefundPreview — 예약을 취소하면 얼마를 돌려받는지 (GET /reservations/{id}/refund-preview)
class RefundPreview {
  final bool cancellable;
  final String? reason; // 취소할 수 없을 때의 이유
  final bool paid;
  final int paidAmount;
  final int refundPercent;
  final int refundAmount;
  final int? daysBeforeStart;
  final bool cancelledByHost; // 호스트가 취소하면 전액 환불
  const RefundPreview({required this.cancellable, this.reason, this.paid = false, this.paidAmount = 0, this.refundPercent = 0, this.refundAmount = 0, this.daysBeforeStart, this.cancelledByHost = false});
}

/// 예약 일정 표시 — 날짜 없는 요청글을 수락한 예약은 서버에서 날짜가 비어 온다. 하루짜리는 날짜 하나만
String reservationPeriod(String? start, String? end) {
  if (start == null || end == null) return '일정 협의';
  final s = start.replaceAll('-', '.'), e = end.replaceAll('-', '.');
  return s == e ? s : '$s — $e';
}

/// 이용 시작일이 오늘보다 앞이면 이미 시작했거나 지난 예약 — 서버도 이런 예약은 취소를 막는다(시작일 당일은 아직 아님).
/// 날짜가 없으면(일정 협의) false
bool reservationStarted(String? startDate, {DateTime? now}) {
  final s = DateTime.tryParse(startDate ?? '');
  if (s == null) return false;
  final n = now ?? clock.now();
  return DateTime(s.year, s.month, s.day).isBefore(DateTime(n.year, n.month, n.day));
}

/// 결제 상태 표시 문구. 환불 금액이 0이면 PAID로 남고 예약만 취소된다
String paymentStatusLabel(String? status) => switch (status) {
  'PAID' => '결제완료',
  'REFUNDED' => '전액 환불',
  'PARTIAL_REFUNDED' => '일부 환불',
  _ => '결제대기',
};

// ── NotifItem
class NotifItem {
  final String id;   // ✅ API 연동 기준 키
  final String type; // 'quote' | 'chat' | 'review' | 'system'
  final String title;
  final String body;
  final String time;
  final bool isRead;
  final String kind; // 백엔드 원본 타입 (예: AI_PICK_REQUEST) — 로컬에서 만든 알림은 ''
  final String? targetType; // 눌렀을 때 이동할 곳: POST | RESERVATION | CHAT_ROOM | SERVICE (없으면 null)
  final String? targetId;
  const NotifItem({required this.id, required this.type, required this.title, required this.body, required this.time, required this.isRead, this.kind = '', this.targetType, this.targetId});

  /// 읽은 상태로 바꾼 사본 (isRead는 final)
  NotifItem asRead() => NotifItem(id: id, type: type, title: title, body: body, time: time, isRead: true, kind: kind, targetType: targetType, targetId: targetId);

  /// 누르면 이동할 곳이 있는지 — AI 픽·관심 알림은 대상이 없어도 요청 보드로 보낸다(main_navigation)
  bool get canOpen => targetId != null || kind == 'AI_PICK_REQUEST' || kind == 'HOST_INTEREST_RECEIVED';

  factory NotifItem.fromJson(Map<String, dynamic> j) => NotifItem(
    id: j['id'] as String,
    type: j['type'] as String,
    title: j['title'] as String,
    body: j['body'] as String,
    time: j['time'] as String,
    isRead: j['isRead'] as bool,
  );
}

// ✅ 뮤터블 — 새 알림 실시간 추가 가능 (🔄 ApiService.fetchNotifications()로 교체)

// ── KeywordAlertItem — 새 요청글 키워드 알림 (GET /keyword-alerts)
class KeywordAlertItem {
  final String id; // alertId
  final String keyword;
  const KeywordAlertItem({required this.id, required this.keyword});
}

// ── PostEditData — 요청글 수정용 원본 값 (화면용 PostData는 "35명"처럼 가공돼 있다)
class PostEditData {
  final String title, content, region;
  final DateTime? startDate, endDate;
  final int? headcount, budget; // budget은 원 단위
  final String? category; // 백엔드 enum 값 그대로
  const PostEditData({required this.title, required this.content, required this.region, this.startDate, this.endDate, this.headcount, this.budget, this.category});
}

// ── PostData / BidItem
class PostData {
  final String id; // ✅ API 연동 기준 키
  final String title, cat, catEmoji, loc, count, budget;
  final int bidCount;
  final String authorName, authorBadge, detail, deadline;
  final String? schedule; // ✅ 모임 일정 (e.g. '2026.06.19 — 2026.06.20 (1박)')
  final List<String> tags;
  final List<BidItem> bids;
  final String status; // RECRUITING | CLOSED | COMPLETED (백엔드 실제 상태 — COMPLETED: 수락한 견적의 결제까지 끝남)
  final int? userId; // ✅ 작성자(게스트) userId — 현재 로그인 사용자와 비교해 소유 여부 판단

  bool get isOpen => status == 'RECRUITING';
  bool get isCompleted => status == 'COMPLETED';

  /// 바뀐 값만 넣어 새 객체를 만든다 (Mock 모드의 요청글 수정·마감용)
  PostData copyWith({List<BidItem>? bids, String? title, String? loc, String? count, String? budget, String? detail, String? deadline, String? schedule, String? status}) => PostData(
    id: id, title: title ?? this.title, cat: cat, catEmoji: catEmoji, loc: loc ?? this.loc,
    count: count ?? this.count, budget: budget ?? this.budget, bidCount: bids?.length ?? bidCount,
    authorName: authorName, authorBadge: authorBadge, detail: detail ?? this.detail,
    deadline: deadline ?? this.deadline, schedule: schedule ?? this.schedule,
    tags: tags, bids: bids ?? this.bids, status: status ?? this.status, userId: userId,
  );

  const PostData({
    required this.id,
    required this.title, required this.cat, required this.catEmoji,
    required this.loc, required this.count, required this.budget,
    required this.bidCount, required this.authorName, required this.authorBadge,
    required this.detail, required this.deadline,
    required this.tags, required this.bids,
    this.schedule,
    this.status = 'RECRUITING',
    this.userId,
  });

  // ✅ 백엔드 연동 시 JSON 변환
  factory PostData.fromJson(Map<String, dynamic> j) => PostData(
    id: j['id'] as String,
    title: j['title'] as String,
    cat: j['cat'] as String,
    catEmoji: j['catEmoji'] as String,
    loc: j['loc'] as String,
    count: j['count'] as String,
    budget: j['budget'] as String,
    bidCount: j['bidCount'] as int,
    authorName: j['authorName'] as String,
    authorBadge: j['authorBadge'] as String,
    detail: j['detail'] as String,
    deadline: j['deadline'] as String,
    tags: List<String>.from(j['tags'] as List),
    bids: (j['bids'] as List).map((b) => BidItem.fromJson(b as Map<String, dynamic>)).toList(),
  );

  Map<String, dynamic> toJson() => {
    'id': id, 'title': title, 'cat': cat, 'catEmoji': catEmoji,
    'loc': loc, 'count': count, 'budget': budget, 'bidCount': bidCount,
    'authorName': authorName, 'authorBadge': authorBadge,
    'detail': detail, 'deadline': deadline, 'tags': tags,
  };
}

class BidItem {
  final String id; // ✅ API 연동 기준 키
  final String hostName, badge, price, message, time;
  final Color color;
  final int? hostId; // 내가 보낸 견적인지 구분
  final String? status; // 서버 견적 상태 PENDING·ACCEPTED (거절된 견적은 목록에서 뺀다) — 마감된 글에서 누가 선택됐는지 보여준다
  const BidItem({this.hostId, this.status, required this.id, required this.hostName, required this.badge, required this.price, required this.message, required this.time, required this.color});

  factory BidItem.fromJson(Map<String, dynamic> j) => BidItem(
    id: j['id'] as String,
    hostName: j['hostName'] as String,
    badge: j['badge'] as String,
    price: j['price'] as String,
    message: j['message'] as String,
    time: j['time'] as String,
    color: AppColors.primary, // UI 색상은 프론트에서 결정
  );
}

// ✅ 마이페이지 내 견적 목록 — 전역 공유 (QuotePage 등록 시 바로 추가)
final kMyQuotes = <Map<String, String>>[];

// ✅ 뮤터블 — 전역 공유 (🔄 ApiService.fetchPosts() 결과로 채워짐)
final kPosts = <PostData>[];

// ── 게시글 상세 페이지 ──────────────────────────

// ── ReviewItem / ServiceItem (+ mock 데이터)
class ReviewItem {
  final String id; // ✅ API 연동 기준 키
  final String name;
  final String date;
  final double rating;
  final String comment;
  const ReviewItem({required this.id, required this.name, required this.date, required this.rating, required this.comment});

  factory ReviewItem.fromJson(Map<String, dynamic> j) => ReviewItem(
    id: j['id'] as String,
    name: j['name'] as String,
    date: j['date'] as String,
    rating: (j['rating'] as num).toDouble(),
    comment: j['comment'] as String,
  );

  Map<String, dynamic> toJson() => {
    'id': id, 'name': name, 'date': date, 'rating': rating, 'comment': comment,
  };
}

// ── ImageItem — 서비스·옵션 사진 한 장 (첫 번째가 대표 사진)
class ImageItem {
  final String id; // imageId — 삭제·순서 변경에 쓴다
  final String url;
  const ImageItem({required this.id, required this.url});
}

// ✅ 실제 예약(Reservation) 생성 시 사용 — HostService의 실제 ServiceOption
class ServiceOptionData {
  final String id;
  final String name;
  final String? description;
  final int price;
  final int capacity; // ✅ 이 옵션의 최대 수용 인원 (작은방/큰방, 소형/대형버스 등 옵션별로 다름)
  final int? baseCapacity; // 기준 인원 — 없으면 null
  final List<String> amenities; // 편의시설
  final String? imageUrl; // 대표 사진 (images의 첫 번째)
  final List<ImageItem> images;
  const ServiceOptionData({required this.id, required this.name, this.description, required this.price, required this.capacity, this.baseCapacity, this.amenities = const [], this.imageUrl, this.images = const []});

  ServiceOptionData withImages(List<ImageItem> next) => ServiceOptionData(
    id: id, name: name, description: description, price: price, capacity: capacity,
    baseCapacity: baseCapacity, amenities: amenities,
    imageUrl: next.isEmpty ? null : next.first.url, images: next,
  );
}

/// 가격이 무엇의 가격인지 — 백엔드 옵션 상세의 priceUnit과 같은 기준
String priceUnitOf(String category) => switch (category) {
  '펜션' => '1박',
  '전세버스' => '1대',
  '식당' => '1인',
  '워크숍' || '파티룸' => '1일',
  _ => '',
};

int _daysBetween(DateTime start, DateTime end) => end.isAfter(start)
    ? DateTime.utc(end.year, end.month, end.day).difference(DateTime.utc(start.year, start.month, start.day)).inDays
    : 0;

/// 이 인원·일정이면 보통 얼마인지 — 등록된 서비스마다 가장 싼 옵션의 예약 총액(estimateBookingTotal)을 내고 그 중간값.
/// 요청서의 "평균 시세"는 옵션 1개(객실·차량 1대) 기준이라, 20명 단체는 객실 여러 개가 필요해 실제 제안(84~97만원)과
/// 단위가 달랐다(11/14 사용성 점검). 처음 쓰는 손님이 그 시세에 맞춰 예산을 낮추지 않게 단체 기준 금액을 보여 준다
({int median, int services})? groupPriceEstimate(String category, Iterable<ServiceItem> services, int headcount, DateTime start, DateTime end) {
  final totals = <int>[];
  for (final s in services.where((s) => s.category == category)) {
    int? best;
    for (final o in s.options.where((o) => o.price > 0)) {
      final t = estimateBookingTotal(category, o.price, o.capacity, headcount, start, end);
      if (best == null || t < best) best = t;
    }
    if (best != null) totals.add(best);
  }
  if (totals.isEmpty) return null;
  totals.sort();
  final mid = totals.length ~/ 2;
  final median = totals.length.isOdd ? totals[mid] : ((totals[mid - 1] + totals[mid]) / 2).round();
  return (median: median, services: totals.length);
}

/// 바로 예약 총액 — 백엔드 PriceEstimator와 같은 규칙.
/// 펜션 = 1박 가격 × 박수(최소 1) × 객실 수, 전세버스 = 1대 1일 가격 × 일수 × 대수, 식당 = 1인 가격 × 인원, 워크숍·파티룸 = 1일 가격 × 일수.
/// 예: 1박 68만원 펜션을 2박 → 136만원 (전에는 박수·인원과 관계없이 1회 가격만 결제됐다 — 통합테스트 I-02)
int estimateBookingTotal(String category, int price, int capacity, int headcount, DateTime start, DateTime end) {
  final gap = _daysBetween(start, end);
  final nights = gap < 1 ? 1 : gap;
  final days = gap + 1;
  final units = headcount <= 0 || capacity <= 0 ? 1 : ((headcount + capacity - 1) ~/ capacity).clamp(1, 1 << 20);
  return switch (category) {
    '펜션' => price * nights * units,
    '전세버스' => price * days * units,
    '식당' => price * (headcount < 1 ? 1 : headcount),
    '워크숍' || '파티룸' => price * days,
    _ => price,
  };
}

/// 총액이 어떻게 나왔는지 — "× 2박"처럼. 1회분 그대로면 null
String? bookingTotalBreakdown(String category, int headcount, DateTime start, DateTime end) {
  final gap = _daysBetween(start, end);
  final (count, unit) = switch (category) {
    '펜션' => (gap < 1 ? 1 : gap, '박'),
    '전세버스' || '워크숍' || '파티룸' => (gap + 1, '일'),
    '식당' => (headcount < 1 ? 1 : headcount, '명'),
    _ => (1, ''),
  };
  return count <= 1 ? null : '× $count$unit';
}

/// 하루만 이용하는 카테고리 — 식당은 날짜 하나만 고른다 (팀 테스트 11/11: 식당을 7박 8일로 고를 수 있었다)
bool isSingleDayCategory(String category) => category == '식당';

/// 숙박(펜션)은 퇴실일 밤을 쓰지 않는다 — 백엔드 DateAvailability와 같은 규칙.
/// 10/17에 다른 손님이 입실해도 10/15~10/17(2박)은 예약할 수 있다. 차량·대관은 마지막 날까지 쓴다
bool occupiesLastDay(String category) => category != '펜션';

// ── OptionDetail — 옵션 상세 페이지 (GET /services/{id}/options/{optionId})
class OptionDetail {
  final ServiceOptionData option;
  final String priceUnit; // "1박", "1대", "1인", "1일"
  final List<DateTimeRange> bookedPeriods; // 이미 예약된 기간 (끝 날짜 포함)
  final List<ServiceOptionData> otherOptions; // 같은 서비스의 다른 옵션
  const OptionDetail({required this.option, required this.priceUnit, this.bookedPeriods = const [], this.otherOptions = const []});

  /// 그 날짜가 이미 예약되어 있으면 true
  bool isBooked(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return bookedPeriods.any((p) => !d.isBefore(p.start) && !d.isAfter(p.end));
  }

  /// [start]~[end] 사이에 이미 예약된 날이 끼는지. [lastDayFree](펜션)면 묵는 밤만 본다 — 퇴실일은 빼고, 당일 1박이면 시작일
  bool overlapsBooked(DateTime start, DateTime end, {bool lastDayFree = false}) {
    final last = lastDayFree && end.isAfter(start) ? end.subtract(const Duration(days: 1)) : end;
    for (var d = start; !d.isAfter(last); d = d.add(const Duration(days: 1))) {
      if (isBooked(d)) return true;
    }
    return false;
  }
}

class ServiceItem {
  final String id;
  final String title;
  final String location;
  final String price;
  final String score;
  final String reviewCount;
  final String tag;
  final Color tagColor;
  final Color cardColor;
  final IconData icon;
  final String category;
  final List<String> chips;
  final String hostName;
  final String hostBadge;
  final String description;
  final List<String> highlights;
  final List<ReviewItem> reviews;
  final List<ServiceOptionData> options; // ✅ 실제 예약 가능한 옵션 (백엔드 연동 시 채워짐)
  final int? hostId;
  final String? imageUrl; // 대표 사진 (images의 첫 번째)
  final List<ImageItem> images;

  const ServiceItem({
    required this.id,
    required this.title,
    required this.location,
    required this.price,
    required this.score,
    required this.reviewCount,
    required this.tag,
    required this.tagColor,
    required this.cardColor,
    required this.icon,
    required this.category,
    required this.chips,
    required this.hostName,
    required this.hostBadge,
    required this.description,
    required this.highlights,
    required this.reviews,
    this.options = const [],
    this.hostId,
    this.imageUrl,
    this.images = const [],
  });

  /// 바뀐 값만 넣어 새 객체를 만든다 (Mock 모드의 서비스 수정·사진 변경용)
  ServiceItem copyWith({String? title, String? location, String? price, String? category, String? description, List<ServiceOptionData>? options, List<ImageItem>? images}) {
    final nextImages = images ?? this.images;
    return ServiceItem(
      id: id, title: title ?? this.title, location: location ?? this.location, price: price ?? this.price,
      score: score, reviewCount: reviewCount, tag: tag, tagColor: tagColor, cardColor: cardColor, icon: icon,
      category: category ?? this.category, chips: chips, hostName: hostName, hostBadge: hostBadge,
      description: description ?? this.description, highlights: highlights, reviews: reviews,
      options: options ?? this.options, hostId: hostId,
      imageUrl: nextImages.isEmpty ? null : nextImages.first.url, images: nextImages,
    );
  }

  // ✅ 백엔드 연동 시 JSON 변환
  // tagColor, cardColor, icon은 category 기반으로 프론트에서 결정
  factory ServiceItem.fromJson(Map<String, dynamic> j) => ServiceItem(
    id: j['id'] as String,
    title: j['title'] as String,
    location: j['location'] as String,
    price: j['price'] as String,
    score: j['score'] as String,
    reviewCount: j['reviewCount'] as String,
    tag: j['tag'] as String,
    tagColor: AppColors.primary,   // 🔄 category별 프론트 매핑
    cardColor: AppColors.primary3, // 🔄 category별 프론트 매핑
    icon: Icons.home_work_rounded, // 🔄 category별 프론트 매핑
    category: j['category'] as String,
    chips: List<String>.from(j['chips'] as List),
    hostName: j['hostName'] as String,
    hostBadge: j['hostBadge'] as String,
    description: j['description'] as String,
    highlights: List<String>.from(j['highlights'] as List),
    reviews: (j['reviews'] as List? ?? [])
        .map((r) => ReviewItem.fromJson(r as Map<String, dynamic>))
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'id': id, 'title': title, 'location': location,
    'price': price, 'score': score, 'reviewCount': reviewCount,
    'tag': tag, 'category': category, 'chips': chips,
    'hostName': hostName, 'hostBadge': hostBadge,
    'description': description, 'highlights': highlights,
  };
}

// ✅ 뮤터블 — 전역 공유 (🔄 ApiService.fetchServices() 결과로 채워짐)
final kServices = <ServiceItem>[];
/// 공개 서비스 목록을 서버에서 받은 적이 있는지 — "0개"(빈 DB)와 "아직 못 받음"(불러오기 실패)을 가른다 (11/16 Q351)
bool kServicesLoaded = false;

// ── AiMatchItem — AI 픽 매칭 결과 한 건 (POST /ai-pick/matches 응답)
class AiMatchItem {
  final String serviceId;  // 알림 보낼 때 그대로 돌려보내는 키
  final String category;   // 프론트 카테고리명 (펜션/식당/…)
  final String title;
  final String region;
  final String priceLabel; // 예) '1박 32만원~', '1인 1.8만원~'
  final double rating;
  final int reviewCount;
  final double score;      // 높을수록 조건에 잘 맞음
  final int? matchPercent;   // 말한 조건 중 이 서비스가 만족하는 비율(0~100). 말한 조건이 없으면 null
  final List<String> matched; // 만족하는 조건 (예: 펜션, 가평, 20명 수용, 예산 이내, 바비큐)
  final List<String> missed;  // 만족하지 못하는 조건 (예: 노래방, 예산 초과)
  const AiMatchItem({
    required this.serviceId,
    required this.category,
    required this.title,
    required this.region,
    required this.priceLabel,
    required this.rating,
    required this.reviewCount,
    this.score = 0,
    this.matchPercent,
    this.matched = const [],
    this.missed = const [],
  });
}

// ════════════════════════════════════════════════

// ── ChatRoom (+ mock 데이터)
class ChatRoom {
  final String id;
  final String hostName;
  final String hostType;
  final String lastMessage;
  final String time;
  final Color color;
  final IconData icon;
  final bool isOnline;
  final String? quotePrice;
  final String? quotePeriod;
  final String? quotePeople;
  final String? quoteDeadline;
  final String? quoteDescription; // 사장님이 채팅에서 견적을 고칠 때 원래 설명을 채운다
  final String? quoteId;    // ✅ 실제 견적 수락/거절 API 호출용
  final String? quoteStatus; // PENDING/ACCEPTED/REJECTED
  final String? postId; // 같은 호스트와 글마다 방이 따로 있어 글로 구분한다
  final String? postTitle; // 어떤 요청의 대화인지 목록과 머리글에 보여준다
  final bool isGuest; // ✅ 현재 로그인한 내가 이 채팅방에서 게스트인지 (견적 수락/거절은 게스트만 가능)

  const ChatRoom({
    required this.id,
    required this.hostName,
    required this.hostType,
    required this.lastMessage,
    required this.time,
    required this.color,
    required this.icon,
    required this.isOnline,
    this.isGuest = true,
    this.postId,
    this.postTitle,
    this.quotePrice,
    this.quotePeriod,
    this.quotePeople,
    this.quoteDeadline,
    this.quoteDescription,
    this.quoteId,
    this.quoteStatus,
  });

  // ✅ 백엔드 연동 시 JSON 변환
  // color, icon은 hostType 기반으로 프론트에서 결정
  factory ChatRoom.fromJson(Map<String, dynamic> j) => ChatRoom(
    id: j['id'] as String,
    hostName: j['hostName'] as String,
    hostType: j['hostType'] as String,
    lastMessage: j['lastMessage'] as String,
    time: j['time'] as String,
    color: AppColors.primary,        // 🔄 hostType별 프론트 매핑
    icon: Icons.home_work_rounded,   // 🔄 hostType별 프론트 매핑
    isOnline: j['isOnline'] as bool,
    isGuest: j['isGuest'] as bool? ?? true,
    quotePrice: j['quotePrice'] as String?,
    quotePeriod: j['quotePeriod'] as String?,
    quotePeople: j['quotePeople'] as String?,
    quoteDeadline: j['quoteDeadline'] as String?,
    quoteId: j['quoteId'] as String?,
    quoteStatus: j['quoteStatus'] as String?,
  );

  // ✅ lastMessage/time 갱신용 — ChatRoom이 불변이라 교체 방식으로 업데이트
  ChatRoom copyWith({String? lastMessage, String? time, bool? isOnline, String? quoteStatus, String? quotePrice, String? quoteDescription}) => ChatRoom(
    id: id,
    hostName: hostName,
    hostType: hostType,
    lastMessage: lastMessage ?? this.lastMessage,
    time: time ?? this.time,
    color: color,
    icon: icon,
    isOnline: isOnline ?? this.isOnline,
    isGuest: isGuest,
    quotePrice: quotePrice ?? this.quotePrice,
    quotePeriod: quotePeriod,
    quotePeople: quotePeople,
    quoteDeadline: quoteDeadline,
    quoteDescription: quoteDescription ?? this.quoteDescription,
    quoteId: quoteId,
    quoteStatus: quoteStatus ?? this.quoteStatus,
    postId: postId,
    postTitle: postTitle,
  );
}

// ✅ 뮤터블 — 전역 공유 (🔄 ApiService.fetchChatRooms() 결과로 채워짐)
final kChatRooms = <ChatRoom>[];

/// 손님이 같은 요청의 다른 제안을 이미 수락했거나 요청을 마감해서 더는 고를 수 없는 제안인지.
/// 고르지 않은 사장님 견적은 PENDING으로 남아, 결제까지 끝낸 뒤에도 그 방에 "제안 수락" 버튼이 살아 있었다 (11/14 사용성 Q285)
bool quoteClosedForGuest(ChatRoom room) {
  if (!room.isGuest || room.postId == null) return false;
  final siblingAccepted = kChatRooms.any((r) => r.id != room.id && r.postId == room.postId && r.quoteStatus == 'ACCEPTED');
  // 백엔드 L-05(수락하면 나머지 견적 자동 거절)가 배포되면 고르지 않은 견적은 REJECTED로 온다 — 손님이 거절한 게 아니므로 "거절함"이 아니라 마감
  if (room.quoteStatus == 'REJECTED') return siblingAccepted;
  if (room.quoteStatus != null && room.quoteStatus != 'PENDING') return false;
  if (siblingAccepted) return true;
  final post = kPosts.where((p) => p.id == room.postId).firstOrNull;
  // 이용일이 지난 "모집 중" 요청도 — 서버가 수락을 막는다("일정이 이미 지난 요청"). 요청 상세(Q345)와 같은 기준
  return post != null && !acceptsBids(post);
}

/// 마감(CLOSED)된 제안의 이유 — 다른 제안 수락 / 이용일 지남 / 손님이 마감
String quoteClosedReason(ChatRoom room) {
  if (kChatRooms.any((r) => r.id != room.id && r.postId == room.postId && r.quoteStatus == 'ACCEPTED')) return '다른 제안을 수락해 마감된 요청이에요';
  final post = kPosts.where((p) => p.id == room.postId).firstOrNull;
  if (post != null && post.isOpen) return '이용일이 지나 수락할 수 없는 요청이에요';
  return '마감된 요청이에요';
}

// ✅ 뮤터블 — 전역 공유 (🔄 ApiService.fetchNotifications() 결과로 채워짐)
final kNotifs = <NotifItem>[];
/// kNotifs의 읽음·추가가 바뀌면 올라간다 — 홈 종 배지처럼 kNotifs를 세는 화면이 다시 그린다
final notifsRevision = ValueNotifier<int>(0);
// ✅ 알림 설정에서 꺼둔 알림 종류 ('quote' | 'chat' | 'review' | 'system') — 목록/벨 표시에서 제외
final mutedNotiTypes = <String>{};


