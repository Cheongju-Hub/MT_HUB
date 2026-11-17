import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'models.dart';
import 'user_session.dart';

// ════════════════════════════════════════════════
// 역매칭 서비스 공통 데이터
//  - 카테고리 메타 (색/아이콘/문구)
//  - 카테고리별 "사용자가 고르는 조건" 정의 (NeedField)
//  - 카테고리별 시세 목록 (Listing) — 🔄 실제 연동 시 API 응답으로 교체
// ════════════════════════════════════════════════

/// 요청이 새로 생기거나 제안이 도착할 때 올려서, 화면들이 다시 그려지게 하는 신호
final postsRevision = ValueNotifier<int>(0);

/// 내가(사장님으로) 보낸 견적이 손님에게 거절된 요청글 ID (ApiService가 견적 목록을 받을 때 채운다).
/// 거절된 견적은 목록에서 빠지므로, 이게 없으면 요청 상세에 "견적 보내기"가 다시 나오고 "맞는 새 요청"으로도 다시 센다
final myRejectedQuotePosts = <String>{};

/// 내가(손님으로) 제안을 거절한 사장님 ID — 요청 상세의 "기다리는 동안 둘러보기"에 방금 거절한 사장님을 다시 추천하지 않게
final myRejectedHostIds = <int>{};

/// 아직 제안을 받는 요청 — 서버는 이용일이 지나도 "모집 중"으로 두므로 날짜도 본다 (카드에는 이미 "마감"으로 보인다)
bool acceptsBids(PostData p) => p.isOpen && (daysLeftOf(p) ?? 0) >= 0;

/// 최신 글부터 — 서버(/posts, /posts/me)는 정렬 없이 오래된 글(작은 번호)부터 준다. 실서버에서 요청 보드 "최신순"·마이 "내 요청"이
/// 오래된 글부터 보였고, 방금 올린 요청이 다음 새로고침에 맨 아래로 갔다. 번호가 아닌 ID(Mock)는 받은 순서 그대로
List<PostData> newestFirst(Iterable<PostData> posts) {
  final list = posts.toList();
  final ids = list.map((p) => int.tryParse(p.id)).toList();
  if (ids.any((id) => id == null)) return list;
  final order = List<int>.generate(list.length, (i) => i)..sort((a, b) => ids[b]!.compareTo(ids[a]!));
  return [for (final i in order) list[i]];
}

/// 사장님에게 맞는 요청 — 내 서비스와 같은 카테고리의 모집 중인 남의 요청 중 아직 견적을 안 보낸 것 (거절당한 글도 제외)
bool matchesMyService(PostData p, Set<String> categories) {
  final me = UserSession.instance.userId;
  return acceptsBids(p) && !isMyPost(p) && categories.contains(p.cat) && !p.bids.any((b) => b.hostId != null && b.hostId == me) && !myRejectedQuotePosts.contains(p.id);
}

/// 지난 요청과 같은 조건으로 새 요청서를 열어 달라는 신호 — 어느 화면에서든 보내면 내비게이션이 연다
final requestAgain = ValueNotifier<({String category, Map<String, dynamic> prefill})?>(null);

/// 마이의 하위 화면을 열어 달라는 신호 — 어느 화면에서든 이름을 넣으면 내비게이션이 연다
/// (reservations: 손님 예약 내역·결제, hostReservations: 사장님 받은 예약, hostBoard: 요청 보드의 내 서비스에 맞는 요청)
final openMySubPage = ValueNotifier<String?>(null);

/// 예약 내역을 열면서 이 예약(요청글 id 또는 예약 id)이 결제 대기면 결제 화면까지 바로 연다 — "결제하기"를 누르고 목록에서 한 번 더 찾지 않게
final payTarget = ValueNotifier<String?>(null);

/// 지난 요청글 → 요청서에 미리 채울 값 (인원, 예산, 지역). 맞지 않는 값은 요청서가 무시한다
Map<String, dynamic> prefillFromPost(PostData p) {
  final people = int.tryParse(p.count.replaceAll(RegExp(r'[^\d]'), ''));
  final budgetMan = parseWon(p.budget) ~/ 10000;
  final perPerson = needSpec(p.cat).where((f) => f.key == 'budget').firstOrNull?.perPerson == true;
  return {
    'people': ?people,
    if (budgetMan > 0) 'budget': perPerson && (people ?? 0) > 0 ? (budgetMan / people!).round() : budgetMan,
    'region': p.loc,
  };
}

class CatMeta {
  final String name;
  final String emoji;
  final IconData icon;
  final Color color;
  final Color tint;
  final String tagline;
  const CatMeta(this.name, this.emoji, this.icon, this.color, this.tint, this.tagline);
}

const kCategories = <CatMeta>[
  CatMeta('펜션', '🏡', Icons.cabin_rounded, Color(0xFF12B07B), Color(0xFFE3F8F0), '인원·바비큐·예산만 정하면 끝'),
  CatMeta('식당', '🍽️', Icons.restaurant_rounded, Color(0xFFFF7A3D), Color(0xFFFFEEE3), '단체 회식, 1인 예산으로 제안'),
  CatMeta('전세버스', '🚌', Icons.directions_bus_rounded, Color(0xFF2B7BFF), Color(0xFFE8F1FF), '출발지·도착지만 적으면 제안'),
  CatMeta('워크숍', '🧩', Icons.groups_rounded, Color(0xFF7B5CFA), Color(0xFFEEE9FF), '장소·진행·장비 한 번에'),
  CatMeta('파티룸', '🎉', Icons.celebration_rounded, Color(0xFFF0508C), Color(0xFFFFE8F0), '시간·인원 맞춰 대관 제안'),
];

CatMeta catMeta(String name) =>
    kCategories.firstWhere((c) => c.name == name, orElse: () => kCategories.first);

// ────────────────────────────────────────────────
// 사용자가 고르는 조건
// ────────────────────────────────────────────────
enum NeedType { date, text, slider, single, multi, toggle }

class NeedField {
  final String key;
  final String label;
  final NeedType type;
  final String? hint;
  final List<String> options;
  final int min;
  final int max;
  final int step;
  final int initial; // slider: 초기값 / single: 기본 선택 index
  final String unit; // slider 단위 (명, 만원, 시간)
  final bool perPerson; // 예산 슬라이더가 1인 기준인지
  const NeedField(
    this.key,
    this.label,
    this.type, {
    this.hint,
    this.options = const [],
    this.min = 0,
    this.max = 0,
    this.step = 1,
    this.initial = 0,
    this.unit = '',
    this.perPerson = false,
  });
}

const kNeedSpecs = <String, List<NeedField>>{
  '펜션': [
    NeedField('date', '체크인 날짜', NeedType.date),
    NeedField('nights', '숙박', NeedType.single, options: ['1박', '2박', '3박 이상']),
    NeedField('people', '인원', NeedType.slider, min: 2, max: 100, initial: 20, unit: '명'),
    NeedField('region', '지역', NeedType.single, options: ['청주·충북 근교', '충남·대전', '경기', '강원', '전국 어디든']),
    NeedField('room', '숙소 형태', NeedType.single, options: ['독채', '풀빌라', '여러 동 나눠서']),
    NeedField('bbq', '바비큐 가능해야 해요', NeedType.toggle),
    NeedField('amenities', '있으면 좋은 것', NeedType.multi,
        options: ['수영장', '노래방', '취사 가능', '주차 넉넉', '반려동물', '빔프로젝터', '마당·잔디']),
    NeedField('budget', '예산', NeedType.slider,
        hint: '1박 총액 기준', min: 10, max: 300, step: 10, initial: 100, unit: '만원'),
  ],
  '식당': [
    NeedField('date', '방문 날짜', NeedType.date),
    NeedField('time', '시간대', NeedType.single, options: ['점심', '저녁', '늦은 저녁']),
    NeedField('people', '인원', NeedType.slider, min: 4, max: 100, initial: 30, unit: '명'),
    NeedField('kind', '식사 형태', NeedType.single, options: ['단체 회식', '뷔페형', '케이터링(배달)', '도시락']),
    NeedField('menu', '선호 메뉴', NeedType.multi, options: ['고기·구이', '한식', '회·해산물', '중식', '양식', '치킨·분식']),
    NeedField('room', '단독 룸·홀이 필요해요', NeedType.toggle),
    NeedField('alcohol', '주류 가능해야 해요', NeedType.toggle),
    NeedField('region', '지역', NeedType.single, options: ['청주 시내', '청주 외곽', '충북 전체']),
    NeedField('budget', '예산', NeedType.slider,
        hint: '1인 기준', min: 1, max: 15, step: 1, initial: 3, unit: '만원', perPerson: true),
  ],
  '전세버스': [
    NeedField('date', '출발 날짜', NeedType.date),
    NeedField('from', '출발지', NeedType.text, hint: '예) 충북대 정문'),
    NeedField('to', '도착지', NeedType.text, hint: '예) 가평 펜션'),
    NeedField('trip', '이동 방식', NeedType.single, options: ['왕복', '편도']),
    NeedField('stay', '일정', NeedType.single, options: ['당일', '1박 2일', '2박 3일 이상']),
    NeedField('people', '인원', NeedType.slider, min: 10, max: 60, initial: 40, unit: '명'),
    NeedField('bus', '차량 크기', NeedType.single,
        options: ['중형(25인승)', '대형(45인승)', '리무진(28인승)', '상관없어요'], initial: 3),
    NeedField('options', '있으면 좋은 것', NeedType.multi,
        options: ['마이크·노래방', 'TV', '짐칸 넉넉', 'USB 충전', '휠체어 리프트']),
    NeedField('budget', '예산', NeedType.slider,
        hint: '총액 기준', min: 10, max: 200, step: 5, initial: 60, unit: '만원'),
  ],
  '워크숍': [
    NeedField('date', '진행 날짜', NeedType.date),
    NeedField('people', '인원', NeedType.slider, min: 5, max: 200, initial: 40, unit: '명'),
    NeedField('kind', '워크숍 종류', NeedType.single, options: ['팀빌딩·레크', '세미나·강연', 'MT형 1박', '체육대회']),
    NeedField('time', '진행 시간', NeedType.single, options: ['반나절', '종일', '1박 2일']),
    NeedField('venue', '장소', NeedType.single, options: ['장소까지 포함', '진행·강사만', '장소는 있어요']),
    NeedField('equip', '필요한 장비', NeedType.multi, options: ['빔프로젝터', '음향·마이크', '화이트보드', '와이파이', '간식·다과']),
    NeedField('region', '지역', NeedType.single, options: ['청주 시내', '충북 전체', '충남·대전']),
    NeedField('budget', '예산', NeedType.slider,
        hint: '총액 기준', min: 10, max: 500, step: 10, initial: 100, unit: '만원'),
  ],
  '파티룸': [
    NeedField('date', '이용 날짜', NeedType.date),
    NeedField('start', '시작 시간', NeedType.single, options: ['낮 12시~', '오후 3시~', '오후 6시~', '밤 9시~'], initial: 2),
    NeedField('hours', '이용 시간', NeedType.slider, min: 2, max: 12, initial: 4, unit: '시간'),
    NeedField('people', '인원', NeedType.slider, min: 2, max: 40, initial: 12, unit: '명'),
    NeedField('purpose', '모임 목적', NeedType.single, options: ['생일', '동아리·학과 모임', '종강 파티', '가족 모임', '기타']),
    NeedField('amenities', '있으면 좋은 것', NeedType.multi,
        options: ['빔프로젝터', '노래방', '보드게임', '주방', '데코 소품', '주류 반입']),
    NeedField('region', '지역', NeedType.single, options: ['청주 시내', '청주 외곽 포함']),
    NeedField('budget', '예산', NeedType.slider,
        hint: '총액 기준', min: 3, max: 80, step: 1, initial: 15, unit: '만원'),
  ],
};

List<NeedField> needSpec(String cat) => kNeedSpecs[cat] ?? kNeedSpecs['펜션']!;

// ────────────────────────────────────────────────
// 시세 (요청서의 평균 시세 안내)
// ────────────────────────────────────────────────
class PriceStats {
  final int min;
  final int max;
  final int avg;
  final String unitLabel;
  const PriceStats(this.min, this.max, this.avg, this.unitLabel);
}

/// Mock 시세 — 서버 /stats/prices와 같은 방식: 그 카테고리 모든 옵션 가격의 최소·평균·최대, 옵션이 없으면 null
PriceStats? statsFromServices(String cat, List<ServiceItem> services) {
  final prices = [for (final s in services.where((s) => s.category == cat)) for (final o in s.options) o.price];
  if (prices.isEmpty) return null;
  final sum = prices.fold<int>(0, (a, b) => a + b);
  return PriceStats(prices.reduce((a, b) => a < b ? a : b), prices.reduce((a, b) => a > b ? a : b), (sum / prices.length).round(), statsLabelOf(cat));
}

/// 서버 PriceBasis.statsLabel과 같은 문구
String statsLabelOf(String cat) => switch (cat) {
  '펜션' => '1박 · 객실 기준',
  '전세버스' => '1일 · 차량 1대 기준',
  '식당' => '1인 기준',
  '워크숍' || '파티룸' => '1일 대관 기준',
  _ => '',
};

// ────────────────────────────────────────────────
// 포맷 / 파싱 헬퍼
// ────────────────────────────────────────────────
String won(int v) {
  final s = v.toString();
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return '₩$buf';
}

/// 450000 → '45만원', 18000 → '1.8만원', 5000 → '5,000원'
String wonShort(int v) {
  if (v >= 10000) {
    final man = v / 10000;
    final text = man == man.roundToDouble() ? man.round().toString() : man.toStringAsFixed(1);
    return '$text만원';
  }
  return '${won(v).substring(1)}원';
}

/// '150만원' → 1500000, '₩1,200,000' → 1200000, '제한 없음' → 0
int parseWon(String s) {
  final m = RegExp(r'(\d[\d,]*)').firstMatch(s);
  if (m == null) return 0;
  final n = int.tryParse(m.group(1)!.replaceAll(',', '')) ?? 0;
  return s.contains('만') ? n * 10000 : n;
}

/// 게시글의 제안 수 (mock에서 제안이 늘어나는 경우까지 반영)
int bidCountOf(PostData p) => p.bids.length > p.bidCount ? p.bids.length : p.bidCount;

/// 가장 낮은 제안가 (없으면 0)
int lowestBidOf(PostData p) {
  var low = 0;
  for (final b in p.bids) {
    final v = parseWon(b.price);
    if (v > 0 && (low == 0 || v < low)) low = v;
  }
  return low;
}

/// 마감까지 남은 일수. 파싱 실패 시 null
int? daysLeftOf(PostData p) {
  final d = DateTime.tryParse(p.deadline.replaceAll('.', '-'));
  if (d == null) return null;
  final now = clock.now();
  final today = DateTime(now.year, now.month, now.day);
  return d.difference(today).inDays;
}

/// 내가 올린 요청인지 (userId 우선, 없으면 이름으로)
bool isMyPost(PostData p) {
  final me = UserSession.instance;
  if (p.userId != null) return p.userId == me.userId; // ID가 있으면 ID로만 판단 (동명이인 구분)
  return me.name.isNotEmpty && p.authorName == me.name;
}

/// 요청 일정 표시 — 하루짜리('11.20 — 11.20')는 날짜 하나만
String scheduleLabel(String? schedule) {
  final s = schedule ?? '';
  final dates = s.split(' — ');
  return dates.length == 2 && dates[0] == dates[1] ? dates[0] : s;
}

/// 지금 화면에 열려 있는 채팅방 ID — 그 방의 새 메시지 알림은 배너로 다시 띄우지 않는다 (ChatRoomPage가 채운다)
final openChatRoomId = ValueNotifier<String?>(null);

/// 끝난 요청의 상태 문구 — 제안을 수락해서 닫힌 글은 "수락함", 그냥 마감(직접 마감·기한 지남)은 "마감".
/// 전에는 둘 다 "마감"이라 손님이 예약으로 이어진 요청인지 목록에서 알 수 없었다
String closedLabel(PostData p) => p.isCompleted ? '완료' : p.bids.any((b) => b.status == 'ACCEPTED') ? '수락함' : '마감';

// ── 검색 예시·인기 키워드 ─────────────────────────
// 시연 데이터(demo_catalog, 충북·세종·대전)에 실제로 결과가 있는 말만 쓴다.
// 전에는 "가평 독채 펜션"·"단체 회식"처럼 눌러도 0건인 예시가 있었다 (test/search_keywords_test.dart가 지킨다)
const kSearchExamples = ['대청호 펜션', '45인승 전세버스', '바비큐 펜션', '청주 파티룸', '청주 한우'];
const kPopularKeywords = ['청주', '바비큐', '대청호', '45인승', '빔프로젝터', '루프탑', '파티룸'];

/// 사장님의 대표 사진 — 그 사장님 서비스 중 [cat]과 같은 카테고리 사진이 먼저, 없으면 아무 서비스 사진, 사진이 없으면 null.
/// 채팅 목록·채팅방 머리·제안 카드에서 아이콘 대신 실제 장소 사진을 보여 줄 때 쓴다
String? hostPhotoOf(String hostName, {int? hostId, String? cat}) {
  final withPhoto = kServices.where((s) => s.imageUrl != null && (hostId != null ? s.hostId == hostId : s.hostName == hostName)).toList();
  if (withPhoto.isEmpty) return null;
  return (cat == null ? null : withPhoto.where((s) => s.category == cat).firstOrNull?.imageUrl) ?? withPhoto.first.imageUrl;
}

/// 카테고리 분위기 사진 — 요청 상세 머리처럼 사진이 없는 요청 화면에 깐다(위에 카테고리 색을 덮어 장식임을 보인다).
/// 시연 사진과 같은 Unsplash License 사진(assets/demo_photos/sources.txt)
const kCategoryPhotos = {
  '펜션': 'asset:assets/demo_photos/02.jpg',
  '식당': 'asset:assets/demo_photos/04.jpg',
  '전세버스': 'asset:assets/demo_photos/08.jpg',
  '워크숍': 'asset:assets/demo_photos/10.jpg',
  '파티룸': 'asset:assets/demo_photos/13.jpg',
};
