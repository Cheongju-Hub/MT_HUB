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

/// 사장님에게 맞는 요청 — 내 서비스와 같은 카테고리의 모집 중인 남의 요청 중 아직 견적을 안 보낸 것
bool matchesMyService(PostData p, Set<String> categories) {
  final me = UserSession.instance.userId;
  return p.isOpen && !isMyPost(p) && categories.contains(p.cat) && !p.bids.any((b) => b.hostId != null && b.hostId == me);
}

/// 지난 요청과 같은 조건으로 새 요청서를 열어 달라는 신호 — 어느 화면에서든 보내면 내비게이션이 연다
final requestAgain = ValueNotifier<({String category, Map<String, dynamic> prefill})?>(null);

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
// 시세 목록
// ────────────────────────────────────────────────
class Listing {
  final String id;
  final String cat;
  final String name;
  final String area;
  final double km; // 청주 시내 기준 거리
  final int price; // 원
  final String unitLabel;
  final double rating;
  final int reviews;
  final int popularity; // 높을수록 인기
  final int daysAgo; // 등록 후 경과일 (작을수록 최신)
  final List<String> chips;
  const Listing(this.id, this.cat, this.name, this.area, this.km, this.price, this.unitLabel,
      this.rating, this.reviews, this.popularity, this.daysAgo, this.chips);
}

const kListings = <Listing>[
  // 펜션
  Listing('p1', '펜션', '대청호 숲속 독채', '청주 문의면', 14, 320000, '1박 · 단체 기준', 4.9, 214, 98, 30, ['독채', '바비큐', '최대 20명']),
  Listing('p2', '펜션', '미동산 스테이', '청주 상당구', 9, 260000, '1박 · 단체 기준', 4.7, 98, 71, 5, ['마당', '취사', '최대 15명']),
  Listing('p3', '펜션', '속리산 풀빌라', '보은', 52, 540000, '1박 · 단체 기준', 4.8, 77, 88, 12, ['풀빌라', '수영장', '최대 30명']),
  Listing('p4', '펜션', '의림지 단체펜션', '제천', 98, 480000, '1박 · 단체 기준', 4.6, 131, 64, 60, ['여러 동', '노래방', '최대 40명']),
  Listing('p5', '펜션', '가평 강변 독채', '경기 가평', 135, 690000, '1박 · 단체 기준', 4.9, 305, 95, 3, ['독채', '바비큐', '수영장']),
  Listing('p6', '펜션', '산막이 황토펜션', '괴산', 41, 190000, '1박 · 단체 기준', 4.5, 58, 40, 1, ['황토방', '바비큐', '최대 12명']),
  // 식당
  Listing('r1', '식당', '가경동 숯불 단체룸', '청주 흥덕구', 3, 18000, '1인 기준', 4.7, 322, 93, 8, ['단독 룸', '고기', '주차']),
  Listing('r2', '식당', '율량동 한상 뷔페', '청주 청원구', 5, 15900, '1인 기준', 4.5, 540, 99, 90, ['뷔페', '단체석', '주차']),
  Listing('r3', '식당', '성안길 코스 다이닝 룸', '청주 상당구', 2, 45000, '1인 기준', 4.8, 88, 55, 4, ['단독 룸', '코스', '주류']),
  Listing('r4', '식당', '오창 도시락 케이터링', '청주 오창', 12, 11000, '1인 기준', 4.6, 143, 70, 15, ['도시락', '배달', '최소 20인']),
  Listing('r5', '식당', '산남동 횟집 단체 코스', '청주 서원구', 4, 38000, '1인 기준', 4.4, 61, 38, 30, ['회', '단체석', '주류']),
  Listing('r6', '식당', '문의 장작구이 바비큐', '청주 문의면', 15, 28000, '1인 기준', 4.9, 207, 85, 2, ['바비큐', '야외', '주류']),
  // 전세버스
  Listing('b1', '전세버스', '청주관광 45인승', '청주', 3, 450000, '1대 · 당일 왕복', 4.8, 164, 96, 20, ['45인승', '기사 포함', '마이크']),
  Listing('b2', '전세버스', '충북고속 리무진 28인', '청주', 5, 580000, '1대 · 당일 왕복', 4.9, 92, 74, 6, ['28인승', '리무진', 'TV']),
  Listing('b3', '전세버스', '오송 중형 25인승', '청주 오송', 11, 360000, '1대 · 당일 왕복', 4.6, 71, 52, 40, ['25인승', '기사 포함']),
  Listing('b4', '전세버스', '청원관광 노래방 버스', '청주 청원구', 8, 490000, '1대 · 당일 왕복', 4.7, 133, 82, 10, ['45인승', '노래방', '마이크']),
  Listing('b5', '전세버스', '대전 우등 45인승', '대전', 38, 520000, '1대 · 당일 왕복', 4.5, 55, 45, 2, ['45인승', '우등', '짐칸']),
  Listing('b6', '전세버스', '증평 25인승', '증평', 28, 330000, '1대 · 당일 왕복', 4.4, 33, 30, 75, ['25인승', '기사 포함']),
  // 워크숍
  Listing('w1', '워크숍', '플레이그라운드 팀빌딩', '청주', 6, 600000, '1회 · 40명 기준', 4.8, 112, 91, 14, ['레크', '진행자', '장비 포함']),
  Listing('w2', '워크숍', '세미나룸 대관+음향', '청주 흥덕구', 4, 450000, '1일 · 40명 기준', 4.6, 87, 66, 9, ['빔프로젝터', '음향', '다과']),
  Listing('w3', '워크숍', '괴산 MT형 워크숍', '괴산', 41, 1800000, '1박 · 40명 기준', 4.7, 45, 58, 25, ['1박', '장소 포함', '식사']),
  Listing('w4', '워크숍', '체육대회 풀 진행', '청주 오송', 10, 900000, '1회 · 40명 기준', 4.5, 63, 49, 3, ['체육대회', '진행자', '상품']),
  Listing('w5', '워크숍', '리더십 특강 (외부강사)', '청주', 3, 700000, '2시간 · 40명 기준', 4.9, 74, 80, 50, ['강연', '질의응답']),
  Listing('w6', '워크숍', '대청호 숲 체험', '청주 문의면', 16, 750000, '반나절 · 40명 기준', 4.8, 52, 61, 1, ['야외', '체험', '간식']),
  // 파티룸
  Listing('t1', '파티룸', '율량 감성 파티룸 무드', '청주 청원구', 5, 120000, '4시간 · 12명 기준', 4.8, 188, 94, 12, ['빔프로젝터', '보드게임', '데코']),
  Listing('t2', '파티룸', '성안길 루프탑 룸', '청주 상당구', 2, 180000, '4시간 · 12명 기준', 4.9, 142, 90, 4, ['루프탑', '주류 반입', '음향']),
  Listing('t3', '파티룸', '가경 노래방 파티룸', '청주 흥덕구', 3, 95000, '4시간 · 12명 기준', 4.5, 230, 77, 45, ['노래방', '주방']),
  Listing('t4', '파티룸', '복대 보드게임룸', '청주 흥덕구', 4, 80000, '4시간 · 12명 기준', 4.6, 101, 60, 20, ['보드게임', '빔프로젝터']),
  Listing('t5', '파티룸', '오창 대형 파티룸 30인', '청주 오창', 12, 250000, '4시간 · 30명 기준', 4.7, 59, 48, 7, ['30인', '주방', '음향']),
  Listing('t6', '파티룸', '산남 가족 모임룸', '청주 서원구', 4, 140000, '4시간 · 12명 기준', 4.8, 76, 55, 2, ['가족', '주방', '유아 친화']),
];

const kSortOptions = ['인기순', '최신순', '높은가격순', '낮은가격순', '가까운순'];

/// 등록된 실제 서비스를 카테고리 목록 형식으로 — 샘플 시세(kListings)는 Mock 전용
Listing listingFromService(ServiceItem s) {
  final low = s.options.isEmpty ? 0 : s.options.map((o) => o.price).reduce((a, b) => a < b ? a : b);
  final unit = priceUnitOf(s.category);
  return Listing(s.id, s.category, s.title, s.location, 0, low, unit.isEmpty ? '' : '$unit 기준',
      double.tryParse(s.score) ?? 0, int.tryParse(s.reviewCount) ?? 0, int.tryParse(s.reviewCount) ?? 0, 0, s.chips);
}

/// source를 주면 그 목록을, 없으면 샘플 시세를 정렬한다
List<Listing> listingsFor(String cat, String sort, {List<Listing>? source}) {
  final list = (source ?? kListings).where((l) => l.cat == cat).toList();
  switch (sort) {
    case '최신순':
      list.sort((a, b) => a.daysAgo.compareTo(b.daysAgo));
      break;
    case '높은가격순':
      list.sort((a, b) => b.price.compareTo(a.price));
      break;
    case '낮은가격순':
      list.sort((a, b) => a.price.compareTo(b.price));
      break;
    case '가까운순':
      list.sort((a, b) => a.km.compareTo(b.km));
      break;
    default:
      list.sort((a, b) => b.popularity.compareTo(a.popularity));
  }
  return list;
}

class PriceStats {
  final int min;
  final int max;
  final int avg;
  final String unitLabel;
  const PriceStats(this.min, this.max, this.avg, this.unitLabel);
}

PriceStats statsFor(String cat) {
  final list = kListings.where((l) => l.cat == cat).toList();
  if (list.isEmpty) return const PriceStats(0, 0, 0, '');
  var mn = list.first.price;
  var mx = list.first.price;
  var sum = 0;
  for (final l in list) {
    if (l.price < mn) mn = l.price;
    if (l.price > mx) mx = l.price;
    sum += l.price;
  }
  return PriceStats(mn, mx, (sum / list.length).round(), list.first.unitLabel);
}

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
  final now = DateTime.now();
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
