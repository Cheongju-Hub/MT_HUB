// 시연용 데모 데이터 — Mock 앱(서버 없이 시연)과 실서버 시드 스크립트가 같이 쓴다.
// 두 곳이 같은 내용을 보여주도록 여기서만 고친다. (test/tools/seed_demo_data_test.dart)

class DemoOption {
  final String name;
  final String description;
  final int price;
  final int capacity;
  final int? baseCapacity;
  final List<String> amenities;
  const DemoOption(this.name, this.description, this.price, this.capacity, {this.baseCapacity, this.amenities = const []});
}

class DemoReview {
  final String guest;
  final int rating;
  final String comment;
  const DemoReview(this.guest, this.rating, this.comment);
}

class DemoService {
  final String title;
  final String category; // 펜션·식당·전세버스·워크숍·파티룸
  final String region;
  final String host;
  final String description;
  final List<String> highlights;
  final List<DemoOption> options;
  final List<DemoReview> reviews;
  const DemoService(this.title, this.category, this.region, this.host, this.description, this.highlights, this.options, this.reviews);
}

class DemoBid {
  final String host; // DemoService.host
  final int priceMan; // 만원
  final String message;
  const DemoBid(this.host, this.priceMan, this.message);
}

class DemoRequest {
  final String title;
  final String category;
  final String region;
  final int people;
  final int budgetMan;
  final int daysAhead; // 오늘부터 며칠 뒤 이용
  final int nights;
  final String author;
  final String detail;
  final List<String> tags;
  final List<DemoBid> bids;
  const DemoRequest(this.title, this.category, this.region, this.people, this.budgetMan, this.daysAhead, this.nights, this.author, this.detail, this.tags, this.bids);
}

const demoServices = <DemoService>[
  // ── 펜션 ──
  DemoService('대청호 호수뷰 단체펜션', '펜션', '충북 청주', '대청호스테이', '호수가 보이는 넓은 거실과 바비큐장이 있는 단체 전용 펜션이에요.', ['최대 40명', '호수 전망', '바비큐장'], [
    DemoOption('본관 전체', '방 6개와 대형 거실, 바비큐장을 함께 써요.', 680000, 40, baseCapacity: 25, amenities: ['바비큐', '주차', '노래방', '와이파이']),
    DemoOption('별관 단독', '20명 이하 모임에 맞는 별관이에요.', 380000, 20, baseCapacity: 12, amenities: ['바비큐', '주차', '와이파이']),
  ], [
    DemoReview('정하늘', 5, '학과 MT로 갔는데 호수 뷰가 정말 좋았어요. 바비큐장도 넓어요.'),
    DemoReview('오세린', 5, '사장님이 늦은 체크인도 맞춰 주셨어요.'),
    DemoReview('한지민', 4, '방이 넉넉해서 30명도 편했어요. 수건은 조금 부족했어요.'),
  ]),
  DemoService('속리산 숲속 풀빌라', '펜션', '충북 보은', '속리산힐링', '실내 수영장과 넓은 잔디마당이 있는 풀빌라예요.', ['실내 수영장', '잔디마당', '최대 25명'], [
    DemoOption('풀빌라 전체', '실내 수영장과 방 4개를 함께 써요.', 540000, 25, baseCapacity: 15, amenities: ['수영장', '바비큐', '주차']),
  ], [
    DemoReview('김도현', 5, '수영장이 깨끗하고 따뜻했어요. 동아리 모임 최고였어요.'),
    DemoReview('이수아', 4, '조용해서 쉬기 좋았어요.'),
  ]),
  DemoService('제천 의림지 황토펜션', '펜션', '충북 제천', '의림지황토', '황토방에서 쉬어 가는 가족·단체 펜션이에요.', ['황토방', '족구장', '최대 30명'], [
    DemoOption('황토동 전체', '황토방 5개와 공용 주방을 써요.', 420000, 30, baseCapacity: 18, amenities: ['족구장', '주차', '취사 가능']),
  ], [
    DemoReview('박서준', 5, '족구장에서 친선 경기하고 황토방에서 푹 잤어요.'),
    DemoReview('최유나', 4, '시설은 조금 오래됐지만 깨끗했어요.'),
  ]),
  // ── 식당 ──
  DemoService('청주 한우 단체연회장', '식당', '충북 청주', '한우명가', '룸 분리가 되는 60석 연회장과 단체 한우 코스예요.', ['단독 룸', '60석', '주차 30대'], [
    DemoOption('한우 정식 코스', '1인 기준, 20명부터 예약할 수 있어요.', 45000, 60, baseCapacity: 20, amenities: ['단독 룸', '주차']),
    DemoOption('점심 한상 차림', '1인 기준 점심 단체 메뉴예요.', 25000, 60, baseCapacity: 15, amenities: ['주차']),
  ], [
    DemoReview('윤재희', 5, '회사 송년회로 이용했는데 룸이 분리돼서 좋았어요.'),
    DemoReview('장민서', 5, '고기 질이 정말 좋고 서빙이 빨랐어요.'),
    DemoReview('홍지후', 4, '주차가 편했어요.'),
  ]),
  DemoService('성안길 퓨전 비스트로', '식당', '충북 청주', '비스트로온', '대관이 되는 분위기 좋은 퓨전 레스토랑이에요.', ['통대관', '와인', '최대 40명'], [
    DemoOption('통대관 디너', '1인 기준 코스와 음료 2잔이 포함돼요.', 55000, 40, baseCapacity: 20, amenities: ['통대관', '음향 장비']),
  ], [
    DemoReview('서아린', 5, '생일 파티로 대관했는데 분위기가 너무 좋았어요.'),
    DemoReview('권도윤', 4, '음식이 맛있고 사진이 잘 나와요.'),
  ]),
  DemoService('대전 출장 바비큐 케이터링', '식당', '대전 유성', '그릴마스터', '원하는 장소로 와서 바비큐를 구워 드리는 출장 케이터링이에요.', ['출장 조리', '장비 포함', '최대 150명'], [
    DemoOption('바비큐 뷔페', '1인 기준, 고기와 사이드 6종이에요.', 32000, 150, baseCapacity: 30, amenities: ['출장', '장비 포함']),
  ], [
    DemoReview('문하준', 5, '체육대회에 불렀는데 손이 정말 빨랐어요.'),
    DemoReview('신예은', 5, '정리까지 깔끔하게 해 주셨어요.'),
  ]),
  // ── 전세버스 ──
  DemoService('충북 리무진 버스', '전세버스', '충북 청주', '청주리무진', '좌석이 넓은 28인승 리무진 버스예요.', ['28인승', '리무진', 'USB 충전'], [
    DemoOption('리무진 당일 왕복', '기사 포함, 당일 왕복이에요.', 480000, 28, amenities: ['USB 충전', '와이파이']),
  ], [
    DemoReview('조은우', 5, '좌석이 넓어서 장거리도 편했어요.'),
    DemoReview('배수빈', 4, '기사님이 시간 약속을 잘 지키셨어요.'),
  ]),
  DemoService('세종 45인승 관광버스', '전세버스', '세종', '세종관광', '워크숍·체육대회 이동에 많이 쓰는 45인승 버스예요.', ['45인승', '노래방', '보험 가입'], [
    DemoOption('45인승 당일 왕복', '기사 포함 당일 왕복이에요.', 420000, 45, amenities: ['노래방', '보험']),
    DemoOption('45인승 1박 2일', '기사 숙박비 포함이에요.', 780000, 45, amenities: ['노래방', '보험']),
  ], [
    DemoReview('임하람', 5, '회사 워크숍 이동으로 이용했어요. 차가 깨끗했어요.'),
    DemoReview('노지안', 4, '노래방 기계가 잘 돼서 신났어요.'),
  ]),
  DemoService('중형 25인승 미니버스', '전세버스', '충북 충주', '충주미니버스', '20명 안팎의 소규모 단체 이동에 맞는 버스예요.', ['25인승', '소규모 단체'], [
    DemoOption('25인승 당일 왕복', '기사 포함이에요.', 280000, 25, amenities: ['보험']),
  ], [
    DemoReview('강서윤', 5, '동아리 인원에 딱 맞았어요.'),
  ]),
  // ── 워크숍 ──
  DemoService('괴산 MT형 워크숍 캠프', '워크숍', '충북 괴산', '산막이캠프', '숙박과 팀빌딩 프로그램을 함께 진행하는 캠프예요.', ['숙박 포함', '팀빌딩', '최대 80명'], [
    DemoOption('1박 2일 패키지', '1인 기준 숙박, 식사 3끼, 팀빌딩 2회예요.', 120000, 80, baseCapacity: 30, amenities: ['숙박', '식사', '강당']),
  ], [
    DemoReview('황준서', 5, '팀빌딩 강사님이 진행을 정말 잘하셨어요.'),
    DemoReview('송다은', 5, '식사가 맛있고 강당이 넓었어요.'),
    DemoReview('유건우', 4, '일정이 알차서 만족스러웠어요.'),
  ]),
  DemoService('오송 세미나실 대관', '워크숍', '충북 청주', '오송비즈센터', '빔프로젝터와 음향이 갖춰진 세미나실이에요.', ['빔프로젝터', '50석', 'KTX역 근처'], [
    DemoOption('종일 대관', '9시부터 18시까지예요.', 350000, 50, amenities: ['빔프로젝터', '음향', '와이파이']),
    DemoOption('반나절 대관', '4시간 기준이에요.', 200000, 50, amenities: ['빔프로젝터', '와이파이']),
  ], [
    DemoReview('전채원', 5, 'KTX역에서 가까워서 외부 강사님이 오기 편했어요.'),
    DemoReview('양시우', 4, '장비 연결이 쉬웠어요.'),
  ]),
  DemoService('체육대회 진행 대행', '워크숍', '대전 서구', '레크팡팡', '레크리에이션 강사와 장비를 함께 보내 드려요.', ['강사 파견', '장비 포함', '최대 200명'], [
    DemoOption('체육대회 반나절', '강사 2명과 장비 일체예요.', 900000, 200, amenities: ['강사', '음향', '상품 준비']),
  ], [
    DemoReview('남궁민', 5, '회사 체육대회가 이렇게 재밌을 줄 몰랐어요.'),
    DemoReview('백소율', 5, '진행이 매끄럽고 시간 관리가 좋았어요.'),
  ]),
  // ── 파티룸 ──
  DemoService('충대 앞 루프탑 파티룸', '파티룸', '충북 청주', '루프탑하우스', '야경이 보이는 루프탑과 실내 공간이 있는 파티룸이에요.', ['루프탑', '빔프로젝터', '최대 30명'], [
    DemoOption('저녁 6시간', '18시부터 24시까지예요.', 250000, 30, baseCapacity: 15, amenities: ['빔프로젝터', '음향', '바비큐']),
  ], [
    DemoReview('차예린', 5, '종강 파티로 썼는데 루프탑 야경이 최고였어요.'),
    DemoReview('구민혁', 4, '음향이 좋아서 노래 부르기 좋았어요.'),
  ]),
  DemoService('복대동 프라이빗 파티룸', '파티룸', '충북 청주', '파티스페이스', '생일·브라이덜 샤워에 많이 쓰는 감성 파티룸이에요.', ['포토존', '보드게임', '최대 20명'], [
    DemoOption('4시간 이용', '데코 기본 세트가 포함돼요.', 150000, 20, baseCapacity: 10, amenities: ['포토존', '보드게임']),
  ], [
    DemoReview('엄지아', 5, '포토존이 예뻐서 사진 많이 찍었어요.'),
    DemoReview('하윤호', 5, '사장님이 데코를 미리 준비해 주셨어요.'),
  ]),
  DemoService('세종 대형 연회 파티홀', '파티룸', '세종', '세종파티홀', '100명까지 가능한 대형 파티홀이에요.', ['무대', '음향·조명', '최대 100명'], [
    DemoOption('종일 대관', '무대와 음향·조명이 포함돼요.', 800000, 100, baseCapacity: 50, amenities: ['무대', '음향', '조명']),
  ], [
    DemoReview('석지후', 5, '동문회 행사에 이용했는데 무대가 근사했어요.'),
    DemoReview('편하린', 4, '주차가 조금 붐볐어요.'),
  ]),
];

const demoRequests = <DemoRequest>[
  DemoRequest('경영학과 MT 30명 펜션 찾아요', '펜션', '청주·충북 근교', 30, 120, 16, 1, '정하늘', '바비큐 되고 노래방 있는 곳이면 좋겠어요.', ['바비큐', '노래방'], [
    DemoBid('대청호스테이', 95, '본관 전체로 30명 넉넉해요. 바비큐 숯 무료로 드려요.'),
    DemoBid('의림지황토', 80, '황토방 5개 전체 가능하고 족구장도 쓰실 수 있어요.'),
  ]),
  DemoRequest('회사 송년회 40명 한식 단체석', '식당', '충북 청주', 40, 200, 30, 0, '윤재희', '단독 룸이면 좋겠고 주차가 필요해요.', ['단독 룸', '주차'], [
    DemoBid('한우명가', 180, '단독 룸 60석 가능합니다. 코스 1인 45,000원 기준이에요.'),
  ]),
  DemoRequest('동아리 엠티 버스 대절 25명', '전세버스', '청주 → 가평', 25, 50, 12, 1, '강서윤', '1박 2일 왕복이고 짐이 좀 많아요.', ['1박 2일', '짐 많음'], [
    DemoBid('충주미니버스', 45, '25인승이고 짐칸 넉넉합니다.'),
    DemoBid('청주리무진', 62, '리무진이라 좌석이 넓어요. 장거리 편하게 가세요.'),
  ]),
  DemoRequest('신입사원 팀빌딩 워크숍 60명', '워크숍', '충북 어디든', 60, 800, 25, 1, '황준서', '숙박과 팀빌딩 프로그램이 같이 되면 좋겠어요.', ['숙박', '팀빌딩'], [
    DemoBid('산막이캠프', 720, '1박 2일 패키지로 식사 3끼와 팀빌딩 2회 포함이에요.'),
  ]),
  DemoRequest('종강 파티 20명 파티룸', '파티룸', '충북 청주', 20, 30, 9, 0, '차예린', '빔프로젝터와 음향이 필요해요.', ['빔프로젝터', '음향'], [
    DemoBid('루프탑하우스', 25, '루프탑 야경이 좋아요. 음향 장비 무료예요.'),
    DemoBid('파티스페이스', 18, '포토존과 보드게임 있어요.'),
    DemoBid('세종파티홀', 28, '무대가 있어서 공연도 가능해요.'),
  ]),
  DemoRequest('가족 모임 15명 조용한 펜션', '펜션', '충북 보은', 15, 60, 20, 2, '이수아', '어르신들이 계셔서 조용하고 깨끗한 곳이면 좋겠어요.', ['조용한 곳', '2박'], [
    DemoBid('속리산힐링', 58, '2박 기준으로 맞춰 드릴게요. 실내 수영장도 따뜻해요.'),
  ]),
  DemoRequest('체육대회 진행 맡아주실 분', '워크숍', '대전', 120, 150, 35, 0, '남궁민', '강사와 장비, 상품 준비까지 부탁드려요.', ['강사', '장비'], []),
  DemoRequest('동문회 80명 연회장', '파티룸', '세종', 80, 150, 40, 0, '석지후', '무대와 음향이 있는 곳을 찾아요.', ['무대', '음향'], [
    DemoBid('세종파티홀', 140, '종일 대관에 무대·음향·조명 모두 포함이에요.'),
  ]),
];
