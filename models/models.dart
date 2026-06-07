import 'package:flutter/material.dart';
import '../core/theme.dart';

// ── NotifItem
class NotifItem {
  final String id;   // ✅ API 연동 기준 키
  final String type; // 'quote' | 'chat' | 'review' | 'system'
  final String title;
  final String body;
  final String time;
  final bool isRead;
  const NotifItem({required this.id, required this.type, required this.title, required this.body, required this.time, required this.isRead});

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

// ── PostData / BidItem
class PostData {
  final String id; // ✅ API 연동 기준 키
  final String title, cat, catEmoji, loc, count, budget;
  final int bidCount;
  final String authorName, authorBadge, detail, deadline;
  final String? schedule; // ✅ MT 일정 (e.g. '2026.06.19 — 2026.06.20 (1박)')
  final List<String> tags;
  final List<BidItem> bids;

  const PostData({
    required this.id,
    required this.title, required this.cat, required this.catEmoji,
    required this.loc, required this.count, required this.budget,
    required this.bidCount, required this.authorName, required this.authorBadge,
    required this.detail, required this.deadline,
    required this.tags, required this.bids,
    this.schedule,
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
  const BidItem({required this.id, required this.hostName, required this.badge, required this.price, required this.message, required this.time, required this.color});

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
final kMyQuotes = <Map<String, String>>[
  {'title': '강원도 숙소 구합니다 — 30명, 2박 3일', 'cat': '🏠 숙소', 'date': '2026.06.05', 'status': '모집중', 'bids': '3', 'budget': '500만원'},
  {'title': '서울↔가평 왕복 버스 대절 45인', 'cat': '🚌 버스', 'date': '2026.06.03', 'status': '모집중', 'bids': '7', 'budget': '80만원'},
  {'title': '제주도 MT 오션뷰 숙소 — 20명 2박', 'cat': '🏠 숙소', 'date': '2026.05.28', 'status': '모집중', 'bids': '5', 'budget': '350만원'},
  {'title': 'MT 음향·조명 장비 렌탈', 'cat': '🎤 장비', 'date': '2026.04.20', 'status': '완료', 'bids': '2', 'budget': '30만원'},
  {'title': '40명 케이터링 바베큐 풀서비스', 'cat': '🍖 케이터링', 'date': '2026.04.10', 'status': '완료', 'bids': '3', 'budget': '180만원'},
];

// ✅ 뮤터블 — 견적 등록 시 실시간 추가 가능 (🔄 ApiService.fetchPosts()로 교체)
final kPosts = <PostData>[
  PostData(
    id: 'post_1',
    title: '강원도 숙소 구합니다 — 30명, 2박 3일',
    cat: '숙소', catEmoji: '🏠', loc: '강원도', count: '30명', budget: '500만원',
    bidCount: 3, authorName: '김민준', authorBadge: '일반',
    deadline: '2026.07.15',
    detail: '5월 중순 MT 예정입니다. 바베큐 시설 필수이고 수영장이 있으면 더 좋아요. 독채 펜션이나 별채 형태를 선호합니다. 취사 가능한 공간이 있어야 해요!',
    tags: ['바베큐 필수', '수영장 선호', '취사 가능', '독채/별채'],
    bids: [
      BidItem(id: 'bid_1_1', hostName: '강원펜션 김호스트', badge: '슈퍼호스트', price: '₩420만원', message: '안녕하세요! 저희 펜션이 딱 맞을 것 같아요. 바베큐 + 수영장 완비, 최대 40명 수용 가능합니다 😊', time: '2시간 전', color: AppColors.primary),
      BidItem(id: 'bid_1_2', hostName: '남이섬빌라 최호스트', badge: '인증호스트', price: '₩480만원', message: '노래방까지 포함된 대형 빌라예요. 단독 사용 가능합니다!', time: '5시간 전', color: AppColors.green),
      BidItem(id: 'bid_1_3', hostName: '춘천MT 박호스트', badge: '일반호스트', price: '₩390만원', message: '저렴하게 모시겠습니다. 기본 시설 완비되어 있어요.', time: '어제', color: AppColors.orange),
    ],
  ),
  PostData(
    id: 'post_2',
    title: '서울→가평 왕복 버스 대절 45인',
    cat: '버스', catEmoji: '🚌', loc: '경기도', count: '45명', budget: '80만원',
    bidCount: 7, authorName: '이서준', authorBadge: '일반',
    deadline: '2026.06.20',
    detail: '5월 16일 오전 8시 서울 강남 출발, 18일 오후 6시 가평 출발 예정입니다. 45인승 대형버스 필요하고 USB 충전 되면 좋겠어요.',
    tags: ['45인승', 'USB충전', '강남출발', '왕복'],
    bids: [
      BidItem(id: 'bid_2_1', hostName: '가평버스 박기사', badge: '안전인증', price: '₩75만원', message: '45인승 가능하고 왕복 75만원에 해드릴 수 있어요!', time: '30분 전', color: AppColors.blue),
      BidItem(id: 'bid_2_2', hostName: '서울관광버스', badge: '인증업체', price: '₩80만원', message: 'USB 충전 완비, 안전 운행 보장합니다.', time: '3시간 전', color: AppColors.primary),
    ],
  ),
  PostData(
    id: 'post_3',
    title: 'MT 음향·조명 장비 렌탈 원합니다',
    cat: '장비', catEmoji: '🎤', loc: '경상남도', count: '50명', budget: '30만원',
    bidCount: 1, authorName: '박지은', authorBadge: '일반',
    deadline: '2026.06.10',
    detail: '야외 행사용 PA 스피커 2세트 + 무선 마이크 4개 정도 필요해요. 조명도 간단하게 있으면 좋겠습니다. 세팅 및 철수 포함으로 견적 주시면 감사하겠습니다.',
    tags: ['PA스피커', '무선마이크', '야외행사', '세팅포함'],
    bids: [
      BidItem(id: 'bid_3_1', hostName: 'MT장비렌탈 이대표', badge: '전문업체', price: '₩28만원', message: '음향 풀세트 28만원 견적 드렸습니다. 세팅·철수 포함이에요!', time: '1시간 전', color: AppColors.primary),
    ],
  ),
  PostData(
    id: 'post_4',
    title: '제주도 MT — 20명 2박, 오션뷰 숙소',
    cat: '숙소', catEmoji: '🏠', loc: '제주도', count: '20명', budget: '350만원',
    bidCount: 5, authorName: '최유나', authorBadge: '일반',
    deadline: '2026.07.01',
    detail: '졸업여행 겸 MT입니다. 제주 서귀포 쪽 오션뷰 독채 숙소 원해요. 바다가 보이는 테라스 있으면 최고! 조식 포함이면 더 좋겠어요. 렌터카 픽업 가능하면 좋습니다.',
    tags: ['오션뷰', '독채', '테라스', '조식선호'],
    bids: [
      BidItem(id: 'bid_4_1', hostName: '박제주 호스트', badge: '슈퍼호스트', price: '₩310만원', message: '서귀포 해안가 바로 앞이에요! 테라스에서 일출도 볼 수 있어요 🌅', time: '1시간 전', color: AppColors.orange),
      BidItem(id: 'bid_4_2', hostName: '제주리조트 한대표', badge: '인증호스트', price: '₩340만원', message: '조식 포함, 렌터카 픽업 가능합니다. 전용 수영장도 있어요!', time: '4시간 전', color: AppColors.blue),
      BidItem(id: 'bid_4_3', hostName: '서귀포힐링하우스', badge: '일반호스트', price: '₩290만원', message: '오션뷰 확실하고 가성비 최고예요. 바베큐도 가능합니다.', time: '6시간 전', color: AppColors.green),
    ],
  ),
  PostData(
    id: 'post_5',
    title: '대학 MT 케이터링 — 40명 1박',
    cat: '케이터링', catEmoji: '🍖', loc: '경기도', count: '40명', budget: '180만원',
    bidCount: 4, authorName: '정호준', authorBadge: '일반',
    deadline: '2026.06.25',
    detail: '40명 1박 MT 케이터링 찾습니다. 저녁 바베큐 + 아침 간단식 포함이면 좋겠어요. 재료 준비부터 조리, 뒷정리까지 풀서비스로 견적 부탁드려요. 채식 메뉴 옵션도 있으면 좋겠습니다.',
    tags: ['풀서비스', '저녁바베큐', '조식포함', '채식옵션'],
    bids: [
      BidItem(id: 'bid_5_1', hostName: '최셰프', badge: '인증업체', price: '₩160만원', message: '40명 기준 1인 4만원! 저녁 바베큐 + 조식 포함입니다. 채식 메뉴도 준비 가능해요 🥗', time: '2시간 전', color: AppColors.orange),
      BidItem(id: 'bid_5_2', hostName: '파티쿡 김대표', badge: '전문업체', price: '₩172만원', message: '전문 셰프 2인 파견, 모든 재료·도구 지참합니다.', time: '5시간 전', color: AppColors.primary),
      BidItem(id: 'bid_5_3', hostName: '맛나케이터링', badge: '일반업체', price: '₩148만원', message: '가성비 최고로 맛있게 모시겠습니다!', time: '어제', color: AppColors.green),
    ],
  ),
  PostData(
    id: 'post_6',
    title: '래프팅 + 액티비티 패키지 60명',
    cat: '액티비티', catEmoji: '🎮', loc: '강원도', count: '60명', budget: '250만원',
    bidCount: 3, authorName: '한지우', authorBadge: '일반',
    deadline: '2026.06.30',
    detail: '60명 래프팅 + 짚라인 포함 액티비티 패키지 원합니다. 강원도 인제 or 양평 쪽으로 알아보고 있어요. 안전 강사 동행 필수이고 장비 전부 포함으로 견적 주세요. 단체 할인 가능한지도 알려주세요!',
    tags: ['60명단체', '래프팅', '짚라인', '장비포함'],
    bids: [
      BidItem(id: 'bid_6_1', hostName: '한강원 가이드', badge: '안전인증', price: '₩220만원', message: '인제 내린천 래프팅 + 짚라인 패키지 220만원입니다. 안전 강사 3명 동행해요 ⛑️', time: '3시간 전', color: AppColors.green),
      BidItem(id: 'bid_6_2', hostName: '양평레저파크', badge: '인증업체', price: '₩238만원', message: '짚라인 2코스 + 래프팅 풀패키지. 60명 단체 할인 적용됩니다!', time: '6시간 전', color: AppColors.blue),
      BidItem(id: 'bid_6_3', hostName: '강원익스트림', badge: '일반업체', price: '₩200만원', message: '최저가 보장! 래프팅만 원하시면 더 저렴하게 가능합니다.', time: '1일 전', color: AppColors.orange),
    ],
  ),
  PostData(
    id: 'post_7',
    title: 'MT 단체 사진 촬영 — 25명',
    cat: '포토', catEmoji: '📸', loc: '경기도', count: '25명', budget: '50만원',
    bidCount: 2, authorName: '오소영', authorBadge: '일반',
    deadline: '2026.06.15',
    detail: '25명 MT 단체사진 + 자유 스냅 촬영 원합니다. 3시간 정도 동행해주실 분 찾아요. 보정 파일로 납품해주시면 되고 SNS 업로드용 사이즈로 주시면 좋겠어요. 경기도 가평 펜션에서 촬영 예정입니다.',
    tags: ['스냅촬영', '3시간', '보정포함', 'SNS최적화'],
    bids: [
      BidItem(id: 'bid_7_1', hostName: '정포토 작가', badge: '프리미엄', price: '₩45만원', message: '3시간 동행 + 보정 100장 납품, SNS 최적화 파일 포함입니다 📷', time: '1시간 전', color: AppColors.primary),
      BidItem(id: 'bid_7_2', hostName: '스냅촬영 이작가', badge: '인증작가', price: '₩40만원', message: '3시간 촬영, 50장 보정 납품합니다. 가평 출장 가능해요!', time: '4시간 전', color: AppColors.purple2),
    ],
  ),
  PostData(
    id: 'post_8',
    title: '충청도 펜션 견적 요청 — 35명 1박',
    cat: '숙소', catEmoji: '🏠', loc: '충청도', count: '35명', budget: '200만원',
    bidCount: 0, authorName: '윤채원', authorBadge: '일반',
    deadline: '2026.07.10',
    detail: '충청도 내륙 펜션 1박 찾습니다. 35명 수용 가능한 독채나 별채 형태면 좋겠어요. 수영장이나 워터파크 근처면 더 좋고, 취사 가능한 주방 꼭 필요합니다. 예산은 최대 200만원이에요.',
    tags: ['독채선호', '취사필수', '수영장근처', '35명'],
    bids: [],
  ),
];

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
  });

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

const kReviews1 = [
  ReviewItem(id: 'rev_1_1', name: '이지수', date: '2025.04.12', rating: 5.0, comment: '진짜 최고였어요! 바베큐 시설 완벽하고 수영장도 깨끗했어요 ㅎㅎ MT 다음에도 여기 또 올게요 🔥'),
  ReviewItem(id: 'rev_1_2', name: '박준혁', date: '2025.03.28', rating: 5.0, comment: '30명 데리고 갔는데 공간이 넉넉하고 취사도 편했어요. 호스트분도 친절하시고 강추합니다!'),
  ReviewItem(id: 'rev_1_3', name: '김서연', date: '2025.02.15', rating: 4.5, comment: '시설은 정말 좋은데 주차 공간이 조금 좁아요. 그것 빼고는 완벽!'),
];
const kReviews2 = [
  ReviewItem(id: 'rev_2_1', name: '최민준', date: '2025.04.20', rating: 4.5, comment: '60명 단체인데 공간이 생각보다 훨씬 넓어요. 노래방도 있어서 밤새 놀았습니다 ㅋㅋ'),
  ReviewItem(id: 'rev_2_2', name: '정유진', date: '2025.04.01', rating: 5.0, comment: '남이섬 근처라 경치도 좋고 시설도 완벽! MT 필수 코스로 추천해요'),
];
const kReviewsBus = [
  ReviewItem(id: 'rev_3_1', name: '오태양', date: '2025.04.18', rating: 4.5, comment: '기사님 너무 친절하시고 차 안도 깨끗해요. 시간도 칼같이 맞춰주셨어요!'),
  ReviewItem(id: 'rev_3_2', name: '한소희', date: '2025.03.22', rating: 4.0, comment: 'USB 충전도 되고 편했어요. 왕복이라 편리하게 잘 다녀왔습니다'),
];
const kReviewsGear = [
  ReviewItem(id: 'rev_4_1', name: '윤도현', date: '2025.04.10', rating: 5.0, comment: '음향 퀄리티 진짜 미쳤어요. 50명 야외 행사인데 소리 완벽하게 들렸습니다'),
  ReviewItem(id: 'rev_4_2', name: '강예린', date: '2025.03.05', rating: 5.0, comment: '세팅부터 철수까지 전부 해주셔서 너무 편했어요. 다음에도 꼭 쓸게요!'),
];
const kReviewsCatering = [
  ReviewItem(id: 'rev_5_1', name: '배수진', date: '2025.04.22', rating: 5.0, comment: '40명 바베큐였는데 진짜 맛있었어요. 고기도 두툼하고 셰프님이 너무 친절하셨어요!'),
  ReviewItem(id: 'rev_5_2', name: '임준혁', date: '2025.03.18', rating: 4.5, comment: '재료 양이 넉넉해서 좋았어요. 다음번엔 조식도 부탁드리고 싶어요.'),
];
const kReviewsActivity = [
  ReviewItem(id: 'rev_6_1', name: '신예원', date: '2025.04.30', rating: 5.0, comment: '래프팅 처음인데 가이드분이 너무 친절하게 안내해주셔서 엄청 재밌었어요! 짚라인도 최고!'),
  ReviewItem(id: 'rev_6_2', name: '조민석', date: '2025.04.05', rating: 4.5, comment: '60명인데 안전하게 진행해줘서 좋았어요. 다음 MT에도 꼭 다시 예약할게요.'),
];
const kReviewsPhoto = [
  ReviewItem(id: 'rev_7_1', name: '이하은', date: '2025.04.15', rating: 5.0, comment: '사진 퀄리티 대박이에요!! SNS 올렸더니 다들 어디서 찍었냐고 물어봤어요.'),
  ReviewItem(id: 'rev_7_2', name: '문지호', date: '2025.03.28', rating: 5.0, comment: '자연스러운 스냅도 잘 찍어주시고 단체 사진도 완벽해요. 무조건 추천!'),
];

// ✅ 뮤터블 — 필터링/정렬 후 교체 가능 (🔄 ApiService.fetchServices()로 교체)
final kServices = <ServiceItem>[
  ServiceItem(
    id: 'svc_01',
    title: '강원 프리미엄 독채 펜션', location: '강원도 춘천', price: '₩180,000', score: '4.9', reviewCount: '127',
    tag: '인기', tagColor: AppColors.primary, cardColor: AppColors.primary3, icon: Icons.home_work_rounded, category: '숙소',
    chips: ['바베큐', '수영장', '최대 40명'],
    hostName: '김강원 호스트', hostBadge: '슈퍼호스트',
    description: '강원도 춘천 외곽에 위치한 프리미엄 독채 펜션이에요. 최대 40명까지 수용 가능하며 바베큐 시설과 수영장을 완비하고 있어요. MT, 워크숍, 동창회 등 단체 모임에 최적화된 공간이에요.',
    highlights: ['전용 바베큐 데크', '야외 수영장', '취사 가능', '단독 사용', '주차 20대', '와이파이'],
    reviews: kReviews1,
  ),
  ServiceItem(
    id: 'svc_02',
    title: '남이섬 대형 MT 빌라', location: '경기도 가평', price: '₩220,000', score: '4.7', reviewCount: '89',
    tag: '신규', tagColor: AppColors.green, cardColor: AppColors.green3, icon: Icons.villa_rounded, category: '숙소',
    chips: ['노래방', '취사', '최대 60명'],
    hostName: '이남이 호스트', hostBadge: '인증호스트',
    description: '남이섬 바로 옆 대형 MT 빌라로 최대 60명까지 수용 가능해요. 노래방 시설이 갖춰져 있어 밤새 즐길 수 있고, 취사 시설도 완비되어 있어요.',
    highlights: ['프로 노래방 시스템', '대형 취사 시설', '최대 60명', '남이섬 5분', '주차 30대', '단독 사용'],
    reviews: kReviews2,
  ),
  ServiceItem(
    id: 'svc_03',
    title: '제주 서귀포 게스트하우스', location: '제주 서귀포', price: '₩150,000', score: '4.8', reviewCount: '203',
    tag: '추천', tagColor: AppColors.orange, cardColor: Color(0xFFFFF0EB), icon: Icons.beach_access_rounded, category: '숙소',
    chips: ['오션뷰', '단독', '최대 30명'],
    hostName: '박제주 호스트', hostBadge: '슈퍼호스트',
    description: '서귀포 해안가 오션뷰 독채 게스트하우스예요. 최대 30명 수용 가능하며 바다가 보이는 테라스에서 바베큐를 즐길 수 있어요. 제주 MT의 핵심 명소!',
    highlights: ['오션뷰 테라스', '바베큐 가능', '단독 사용', '해변 도보 3분', '렌터카 픽업 가능', '조식 옵션'],
    reviews: kReviews1,
  ),
  ServiceItem(
    id: 'svc_04',
    title: '서울↔가평 45인 관광버스', location: '경기도 가평', price: '₩650,000', score: '4.6', reviewCount: '54',
    tag: '인기', tagColor: AppColors.blue, cardColor: AppColors.blue3, icon: Icons.directions_bus_rounded, category: '버스',
    chips: ['45인승', 'USB충전', '기사포함'],
    hostName: '박드라이브 기사', hostBadge: '안전인증',
    description: '서울 전 지역에서 픽업 가능한 45인승 관광버스 왕복 대절 서비스예요. 베테랑 기사님이 안전하게 모셔드려요. USB 충전, 냉난방 완비.',
    highlights: ['45인승 대형버스', 'USB 충전', '냉난방 완비', '서울 전지역 픽업', '왕복 포함', '기사 대기'],
    reviews: kReviewsBus,
  ),
  ServiceItem(
    id: 'svc_05',
    title: '프리미엄 음향·조명 풀세트', location: '전국 출장', price: '₩280,000', score: '4.9', reviewCount: '41',
    tag: '추천', tagColor: AppColors.primary, cardColor: AppColors.primary3, icon: Icons.speaker_rounded, category: '장비',
    chips: ['PA스피커', '무선마이크', '조명세트'],
    hostName: '이사운드 대표', hostBadge: '전문업체',
    description: '10년 경력 음향 전문 업체가 직접 세팅·운영해드리는 MT 음향 조명 풀패키지예요. PA 스피커, 무선 마이크 4개, LED 조명까지 전부 포함이에요.',
    highlights: ['PA 스피커 2세트', '무선마이크 4개', 'LED 조명 풀세트', '전문 엔지니어 동행', '세팅·철수 포함', '전국 출장'],
    reviews: kReviewsGear,
  ),
  ServiceItem(
    id: 'svc_06',
    title: '바베큐 케이터링 풀패키지', location: '전국 출장', price: '₩45,000', score: '4.7', reviewCount: '76',
    tag: '인기', tagColor: AppColors.orange, cardColor: Color(0xFFFFF0EB), icon: Icons.outdoor_grill_rounded, category: '케이터링',
    chips: ['1인 기준', '재료포함', '셰프동행'],
    hostName: '최셰프', hostBadge: '인증업체',
    description: '전문 셰프가 직접 방문해서 바베큐를 준비해드리는 케이터링 서비스예요. 고기, 채소, 소스 등 재료 전부 포함이고 1인 기준 45,000원이에요.',
    highlights: ['전문 셰프 동행', '재료 전량 포함', '그릴·도구 지참', '최소 20인부터', '전국 출장', '후처리 포함'],
    reviews: kReviews2,
  ),
  ServiceItem(
    id: 'svc_07',
    title: '래프팅 + MT 액티비티', location: '강원도 인제', price: '₩35,000', score: '4.8', reviewCount: '112',
    tag: '핫', tagColor: AppColors.green, cardColor: AppColors.green3, icon: Icons.kayaking_rounded, category: '액티비티',
    chips: ['1인 기준', '장비포함', '안전교육'],
    hostName: '한강원 가이드', hostBadge: '안전인증',
    description: '강원도 인제 내린천에서 즐기는 래프팅 + MT 액티비티 패키지예요. 전문 가이드와 함께 안전하게 즐기고, 장비는 전부 포함이에요.',
    highlights: ['전문 가이드 동행', '안전장비 전량 포함', '안전교육 30분', '1인 35,000원', '최소 10인', '우천 취소 환불'],
    reviews: kReviewsBus,
  ),
  ServiceItem(
    id: 'svc_08',
    title: '단체 MT 포토그래퍼', location: '전국 출장', price: '₩200,000', score: '5.0', reviewCount: '28',
    tag: '프리미엄', tagColor: AppColors.primary, cardColor: AppColors.primary3, icon: Icons.camera_alt_rounded, category: '포토',
    chips: ['4시간', '보정포함', 'SNS용'],
    hostName: '정포토 작가', hostBadge: '프리미엄',
    description: '단체 MT 전문 포토그래퍼가 4시간 동안 현장을 동행하며 추억을 담아드려요. 보정 포함 최종본 100장 이상 제공, SNS 업로드 최적화 사이즈로 드려요.',
    highlights: ['4시간 현장 동행', '보정 포함 100장+', 'SNS 최적화 파일', '3일 내 전달', '전국 출장', '단체 30인 이상'],
    reviews: kReviewsGear,
  ),
  ServiceItem(
    id: 'svc_09',
    title: '제주 서귀포 오션뷰 독채', location: '제주 서귀포', price: '₩150,000', score: '4.8', reviewCount: '203',
    tag: '추천', tagColor: AppColors.orange, cardColor: Color(0xFFFFF0EB), icon: Icons.beach_access_rounded, category: '숙소',
    chips: ['오션뷰', '독채', '최대 30명'],
    hostName: '박제주 호스트', hostBadge: '슈퍼호스트',
    description: '서귀포 해안가 오션뷰 독채 게스트하우스예요. 최대 30명 수용 가능하며 바다가 보이는 테라스에서 바베큐를 즐길 수 있어요. 제주 MT의 핵심 명소!',
    highlights: ['오션뷰 테라스', '바베큐 가능', '단독 사용', '해변 도보 3분', '렌터카 픽업 가능', '조식 옵션'],
    reviews: kReviews1,
  ),
  ServiceItem(
    id: 'svc_10',
    title: '충청도 자연 힐링 펜션', location: '충청 단양', price: '₩120,000', score: '4.6', reviewCount: '88',
    tag: '인기', tagColor: AppColors.green, cardColor: AppColors.green3, icon: Icons.forest_rounded, category: '숙소',
    chips: ['자연경관', '취사가능', '최대 35명'],
    hostName: '강단양 호스트', hostBadge: '인증호스트',
    description: '단양 소백산 자락의 자연 속 힐링 펜션이에요. 최대 35명 수용 가능하고 계곡이 바로 앞에 있어요. 여름 MT에 딱 맞는 장소입니다.',
    highlights: ['계곡 바로 앞', '취사 가능', '최대 35명', '주차 20대', '펫 동반 불가', '와이파이'],
    reviews: kReviews2,
  ),
  ServiceItem(
    id: 'svc_11',
    title: '전국 25인승 미니버스 대절', location: '전국 픽업', price: '₩350,000', score: '4.5', reviewCount: '62',
    tag: '추천', tagColor: AppColors.primary, cardColor: AppColors.primary3, icon: Icons.airport_shuttle_rounded, category: '버스',
    chips: ['25인승', '전국픽업', '기사포함'],
    hostName: '이미니 기사', hostBadge: '안전인증',
    description: '25인승 미니버스로 소규모 MT에 딱 맞는 서비스예요. 전국 어디서나 픽업 가능하고 베테랑 기사님이 안전하게 모셔드려요.',
    highlights: ['25인승 미니버스', '전국 픽업', '안전인증 기사', '냉난방 완비', '와이파이', '왕복 가능'],
    reviews: kReviewsBus,
  ),
  ServiceItem(
    id: 'svc_12',
    title: '파티 풀코스 케이터링', location: '전국 출장', price: '₩55,000', score: '4.8', reviewCount: '91',
    tag: '핫', tagColor: AppColors.orange, cardColor: Color(0xFFFFF0EB), icon: Icons.restaurant_rounded, category: '케이터링',
    chips: ['1인 기준', '풀코스', '재료포함'],
    hostName: '파티쿡 김대표', hostBadge: '전문업체',
    description: '전문 파티 셰프가 직접 방문해 풀코스 케이터링을 제공해드려요. 애피타이저부터 메인, 디저트까지 완성도 높은 메뉴로 MT를 파티처럼 만들어드려요.',
    highlights: ['전문 셰프 동행', '애피·메인·디저트', '재료 전량 포함', '최소 20인부터', '전국 출장', '채식 옵션'],
    reviews: kReviewsCatering,
  ),
  ServiceItem(
    id: 'svc_13',
    title: '짚라인 + 번지 액티비티', location: '강원도 인제', price: '₩55,000', score: '4.9', reviewCount: '78',
    tag: '핫', tagColor: AppColors.blue, cardColor: AppColors.blue3, icon: Icons.paragliding_rounded, category: '액티비티',
    chips: ['1인 기준', '2종 세트', '안전교육'],
    hostName: '강원레저 최대표', hostBadge: '안전인증',
    description: '짚라인 2코스 + 번지점프 세트 패키지예요. 전문 안전 강사 동행으로 안심하고 즐길 수 있어요. 강원도 특유의 자연경관 속에서 스릴을 느껴보세요!',
    highlights: ['짚라인 2코스', '번지점프 포함', '안전강사 동행', '1인 55,000원', '최소 10인', '우천 취소 환불'],
    reviews: kReviewsActivity,
  ),
  ServiceItem(
    id: 'svc_14',
    title: 'MT 스냅 + 단체사진 패키지', location: '전국 출장', price: '₩150,000', score: '4.7', reviewCount: '45',
    tag: '신규', tagColor: AppColors.purple2, cardColor: AppColors.primary3, icon: Icons.photo_camera_rounded, category: '포토',
    chips: ['3시간', '50장보정', '드론샷'],
    hostName: '스냅촬영 이작가', hostBadge: '인증작가',
    description: '드론 항공샷 포함 단체 스냅 촬영 패키지예요. 3시간 현장 동행 후 보정 50장 납품, 드론 항공샷 10장 추가 제공. 하늘에서 내려다보는 단체 사진 한 장이 MT를 특별하게 만들어드려요.',
    highlights: ['3시간 현장 동행', '보정 50장 납품', '드론 항공샷 10장', '전국 출장', '3일 내 전달', 'SNS 최적화'],
    reviews: kReviewsPhoto,
  ),
];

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

  const ChatRoom({
    required this.id,
    required this.hostName,
    required this.hostType,
    required this.lastMessage,
    required this.time,
    required this.color,
    required this.icon,
    required this.isOnline,
    this.quotePrice,
    this.quotePeriod,
    this.quotePeople,
    this.quoteDeadline,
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
    quotePrice: j['quotePrice'] as String?,
    quotePeriod: j['quotePeriod'] as String?,
    quotePeople: j['quotePeople'] as String?,
    quoteDeadline: j['quoteDeadline'] as String?,
  );

  // ✅ lastMessage/time 갱신용 — ChatRoom이 불변이라 교체 방식으로 업데이트
  ChatRoom copyWith({String? lastMessage, String? time, bool? isOnline}) => ChatRoom(
    id: id,
    hostName: hostName,
    hostType: hostType,
    lastMessage: lastMessage ?? this.lastMessage,
    time: time ?? this.time,
    color: color,
    icon: icon,
    isOnline: isOnline ?? this.isOnline,
    quotePrice: quotePrice,
    quotePeriod: quotePeriod,
    quotePeople: quotePeople,
    quoteDeadline: quoteDeadline,
  );
}

// ✅ 뮤터블 — 새 채팅방 추가 가능 (🔄 ApiService.fetchChatRooms()로 교체)
final kChatRooms = <ChatRoom>[
  ChatRoom(id: '1', hostName: '강원펜션 김호스트', hostType: '🏠 숙소', lastMessage: '안녕하세요! 30명 2박 가능합니다. 견적서 확인해보세요 😊', time: '방금', color: AppColors.primary, icon: Icons.home_work_rounded, isOnline: true,
    quotePrice: '₩420,000', quotePeriod: '2박 3일', quotePeople: '30명', quoteDeadline: '2025.05.20'),
  ChatRoom(id: '2', hostName: '가평버스 박기사', hostType: '🚌 버스', lastMessage: '45인승 가능하고 왕복 65만원에 해드릴 수 있어요', time: '12분 전', color: AppColors.blue, icon: Icons.directions_bus_rounded, isOnline: true,
    quotePrice: '₩650,000', quotePeriod: '왕복', quotePeople: '45명', quoteDeadline: '2025.05.18'),
  ChatRoom(id: '3', hostName: 'MT장비렌탈 이대표', hostType: '🎤 장비', lastMessage: '음향 풀세트 28만원 견적 드렸습니다', time: '1시간 전', color: AppColors.orange, icon: Icons.speaker_rounded, isOnline: false,
    quotePrice: '₩280,000', quotePeriod: '1일', quotePeople: '50명', quoteDeadline: '2025.05.22'),
  ChatRoom(id: '4', hostName: '남이섬빌라 최호스트', hostType: '🏠 숙소', lastMessage: '날짜 확인해볼게요! 잠시만요~', time: '어제', color: AppColors.green, icon: Icons.villa_rounded, isOnline: false),
  ChatRoom(id: '5', hostName: '최셰프', hostType: '🍖 케이터링', lastMessage: '40명 기준 1인 4만원으로 맞춰드릴게요!', time: '어제', color: AppColors.orange, icon: Icons.outdoor_grill_rounded, isOnline: true,
    quotePrice: '₩160,000', quotePeriod: '1일', quotePeople: '40명', quoteDeadline: '2025.05.25'),
  ChatRoom(id: '6', hostName: '한강원 가이드', hostType: '🎮 액티비티', lastMessage: '래프팅 코스 안내 드릴게요. 연락 주세요!', time: '2일 전', color: AppColors.green, icon: Icons.kayaking_rounded, isOnline: false),
  ChatRoom(id: '7', hostName: '정포토 작가', hostType: '📸 포토', lastMessage: '드론샷 포함으로 진행 가능합니다!', time: '3일 전', color: AppColors.purple2, icon: Icons.camera_alt_rounded, isOnline: false),
];

// 채팅 메시지 더미 — 타입 명시로 안전하게
final Map<String, List<Map<String, dynamic>>> kMessages = {
  '1': [
    {'isMe': false, 'text': '안녕하세요! 견적 요청 확인했습니다 😊', 'time': '오후 2:10'},
    {'isMe': true, 'text': '네 안녕하세요! 30명 2박 3일 가능한지 여쭤보려고요', 'time': '오후 2:11'},
    {'isMe': false, 'text': '네 충분히 가능합니다! 저희 펜션이 최대 40명까지 수용 가능해요', 'time': '오후 2:12'},
    {'isMe': false, 'text': '바베큐 시설도 완비되어 있고 수영장도 있어요!', 'time': '오후 2:12'},
    {'isMe': true, 'text': '오 좋네요! 가격은 어떻게 되나요?', 'time': '오후 2:14'},
    {'isMe': false, 'text': '30명 기준 1박에 165,000원입니다. 2박이면 총 330,000원이에요', 'time': '오후 2:15'},
    {'isMe': true, 'text': '주차는 몇 대까지 가능한가요?', 'time': '오후 2:17'},
    {'isMe': false, 'text': '주차는 20대까지 가능합니다. 버스 1대도 주차 가능해요!', 'time': '오후 2:18'},
    {'isMe': true, 'text': '좋아요! 5월 16~18일 날짜 가능한지 확인 부탁드려요', 'time': '오후 2:20'},
    {'isMe': false, 'text': '안녕하세요! 30명 2박 가능합니다. 견적서 확인해보세요 😊', 'time': '오후 2:22'},
  ],
  '2': [
    {'isMe': false, 'text': '안녕하세요! 버스 견적 요청 확인했습니다', 'time': '오후 1:00'},
    {'isMe': true, 'text': '45인승으로 가평 왕복 가능할까요?', 'time': '오후 1:02'},
    {'isMe': false, 'text': '네 가능합니다! 45인승 대형버스 운영 중이에요', 'time': '오후 1:04'},
    {'isMe': true, 'text': '출발은 강남역 근처인데 픽업 되나요?', 'time': '오후 1:05'},
    {'isMe': false, 'text': '강남 픽업 가능합니다. 정확한 장소 알려주시면 맞춰드려요', 'time': '오후 1:06'},
    {'isMe': false, 'text': '45인승 가능하고 왕복 65만원에 해드릴 수 있어요', 'time': '오후 1:08'},
    {'isMe': true, 'text': '혹시 USB 충전 가능한 버스인가요?', 'time': '오후 1:10'},
    {'isMe': false, 'text': 'USB 충전 포트 좌석마다 있어요! 편하게 이용하세요', 'time': '오후 1:11'},
  ],
  '3': [
    {'isMe': true, 'text': '음향 장비 렌탈 문의드립니다', 'time': '오전 11:00'},
    {'isMe': false, 'text': '안녕하세요! 어떤 행사 예정이신가요?', 'time': '오전 11:05'},
    {'isMe': true, 'text': '50명 야외 MT인데 PA 스피커랑 무선 마이크 필요해요', 'time': '오전 11:07'},
    {'isMe': false, 'text': 'PA 스피커 2세트 + 무선 마이크 4개 구성으로 견적 드릴게요', 'time': '오전 11:10'},
    {'isMe': true, 'text': '조명도 간단하게 추가 가능한가요?', 'time': '오전 11:12'},
    {'isMe': false, 'text': '조명 기본 패키지 포함 시 5만원 추가됩니다', 'time': '오전 11:14'},
    {'isMe': false, 'text': '음향 풀세트 28만원 견적 드렸습니다. 세팅·철수 포함이에요!', 'time': '오전 11:30'},
  ],
  '4': [
    {'isMe': true, 'text': '5월 16~18일 예약 가능할까요?', 'time': '어제 오후 3:00'},
    {'isMe': false, 'text': '날짜 확인해볼게요! 잠시만요~', 'time': '어제 오후 3:05'},
    {'isMe': false, 'text': '해당 날짜 예약 가능합니다! 인원이 몇 명이신가요?', 'time': '어제 오후 3:10'},
    {'isMe': true, 'text': '60명인데 가능한가요?', 'time': '어제 오후 3:12'},
    {'isMe': false, 'text': '저희 빌라가 최대 60명까지 수용 가능해서 딱 맞네요!', 'time': '어제 오후 3:14'},
    {'isMe': false, 'text': '노래방 시설도 있어서 밤새 즐기실 수 있어요!', 'time': '어제 오후 3:15'},
  ],
  '5': [
    {'isMe': true, 'text': '케이터링 문의드립니다. 40명 바베큐 가능한가요?', 'time': '어제 오전 10:00'},
    {'isMe': false, 'text': '안녕하세요! 40명 충분히 가능합니다', 'time': '어제 오전 10:05'},
    {'isMe': true, 'text': '재료 준비부터 조리까지 다 해주시나요?', 'time': '어제 오전 10:07'},
    {'isMe': false, 'text': '네! 재료 구매, 조리, 서빙, 뒷정리까지 풀서비스예요', 'time': '어제 오전 10:09'},
    {'isMe': true, 'text': '채식 메뉴도 일부 가능한가요?', 'time': '어제 오전 10:12'},
    {'isMe': false, 'text': '채식 메뉴 옵션 가능합니다! 인원 비율 알려주시면 준비해드려요', 'time': '어제 오전 10:14'},
    {'isMe': false, 'text': '40명 기준 1인 4만원으로 맞춰드릴게요!', 'time': '어제 오전 10:20'},
  ],
  '6': [
    {'isMe': true, 'text': '래프팅 패키지 문의드립니다', 'time': '2일 전 오후 2:00'},
    {'isMe': false, 'text': '안녕하세요! 인원이 몇 명이신가요?', 'time': '2일 전 오후 2:05'},
    {'isMe': true, 'text': '60명인데 단체 할인 되나요?', 'time': '2일 전 오후 2:07'},
    {'isMe': false, 'text': '60명 이상 단체는 1인 35,000원에서 30,000원으로 할인 가능해요', 'time': '2일 전 오후 2:10'},
    {'isMe': false, 'text': '래프팅 코스 안내 드릴게요. 연락 주세요!', 'time': '2일 전 오후 2:15'},
  ],
  '7': [
    {'isMe': true, 'text': '단체 사진 촬영 문의드립니다', 'time': '3일 전 오전 11:00'},
    {'isMe': false, 'text': '안녕하세요! 몇 명 촬영 예정이신가요?', 'time': '3일 전 오전 11:10'},
    {'isMe': true, 'text': '25명이고 드론샷도 원해요', 'time': '3일 전 오전 11:12'},
    {'isMe': false, 'text': '드론샷 포함 3시간 기준으로 견적 드릴게요', 'time': '3일 전 오전 11:15'},
    {'isMe': false, 'text': '드론샷 포함으로 진행 가능합니다!', 'time': '3일 전 오전 11:20'},
  ],
};

final kNotifs = <NotifItem>[
  NotifItem(id: 'notif_1', type: 'quote', title: '새 견적이 도착했어요!', body: '강원펜션 김호스트님이 30명 2박 견적 ₩420만원을 보냈어요. 확인해보세요!', time: '방금', isRead: false),
  NotifItem(id: 'notif_2', type: 'quote', title: '견적이 또 왔어요!', body: '남이섬빌라 최호스트님이 ₩480만원 견적을 보냈어요. 총 견적 3개 도착!', time: '12분 전', isRead: false),
  NotifItem(id: 'notif_3', type: 'chat', title: '가평버스 박기사님의 메시지', body: '45인승 가능하고 왕복 65만원에 해드릴 수 있어요. USB 충전 포트 좌석마다 있어요!', time: '1시간 전', isRead: false),
  NotifItem(id: 'notif_8', type: 'quote', title: '케이터링 견적 도착!', body: '최셰프님이 40명 케이터링 ₩160만원 견적을 보냈어요. 채식 메뉴도 포함!', time: '2시간 전', isRead: false),
  NotifItem(id: 'notif_9', type: 'chat', title: '남이섬빌라 최호스트님의 메시지', body: '5월 16~18일 예약 가능합니다! 노래방 시설도 있어요!', time: '3시간 전', isRead: false),
  NotifItem(id: 'notif_4', type: 'system', title: 'MT Hub 공지', body: '5월 황금연휴 특가 서비스가 오픈됐어요! 숙소·버스·장비 동시 견적 받아보세요!', time: '어제', isRead: true),
  NotifItem(id: 'notif_10', type: 'quote', title: '제주도 숙소 견적 마감 임박!', body: '등록하신 제주도 오션뷰 견적 요청이 48시간 후 마감돼요. 총 견적 5개 확인하세요!', time: '어제', isRead: true),
  NotifItem(id: 'notif_5', type: 'review', title: '리뷰 작성을 잊지 마세요!', body: '지난 MT 예약이 완료됐어요. 강원 프리미엄 독채 펜션 호스트에게 리뷰를 남겨주세요!', time: '2일 전', isRead: true),
  NotifItem(id: 'notif_6', type: 'quote', title: '견적 마감 임박!', body: '등록한 버스 견적 요청이 48시간 후 마감돼요. 서둘러 확인하세요!', time: '3일 전', isRead: true),
  NotifItem(id: 'notif_7', type: 'system', title: '회원가입을 축하해요!', body: 'MT Hub에 오신 걸 환영해요! 첫 견적 요청을 해보세요. 평균 2시간 이내 견적이 도착해요.', time: '5일 전', isRead: true),
];


