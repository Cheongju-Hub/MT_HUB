package com.example.mthub.matching.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.matching.dto.MatchResultItem;
import com.example.mthub.matching.dto.MatchSearchResponse;
import com.example.mthub.matching.dto.NotifyHostsResponse;
import com.example.mthub.matching.dto.ParsedCriteria;
import com.example.mthub.matching.entity.MatchRequest;
import com.example.mthub.matching.repository.MatchRequestRepository;
import com.example.mthub.notification.entity.NotificationType;
import com.example.mthub.notification.service.NotificationService;
import com.example.mthub.post.entity.CategoryGroup;
import com.example.mthub.post.entity.PostCategory;
import com.example.mthub.reservation.entity.Reservation;
import com.example.mthub.reservation.repository.ReservationRepository;
import com.example.mthub.review.repository.ReviewRepository;
import com.example.mthub.service.entity.HostService;
import com.example.mthub.service.entity.ServiceOption;
import com.example.mthub.service.repository.HostServiceRepository;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.BDDMockito.given;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;

// ✅ OpenAI 파싱 결과를 목업으로 고정해두고, 매칭 스코어링 로직 자체(GPT 응답 이후 단계)만 검증
// — 실제 OPENAI_API_KEY 없이도 이 서비스의 핵심 로직을 확인할 수 있음
@ExtendWith(MockitoExtension.class)
class MatchServiceTest {

    @Mock private OpenAiMatchParser openAiMatchParser;
    @Mock private MatchRequestRepository matchRequestRepository;
    @Mock private HostServiceRepository hostServiceRepository;
    @Mock private ReviewRepository reviewRepository;
    @Mock private UserRepository userRepository;
    @Mock private NotificationService notificationService;
    @Mock private ReservationRepository reservationRepository;
    @Mock private AiPickRateLimiter rateLimiter;

    @InjectMocks
    private MatchService matchService;

    private User guest;
    private User hostA;
    private User hostB;

    @BeforeEach
    void setUp() {
        org.mockito.Mockito.lenient().when(rateLimiter.tryAcquire(any())).thenReturn(true); // 한도 확인은 별도 테스트에서 검증
        guest = User.builder().userId(1L).name("게스트").email("guest@test.com").password("x").build();
        hostA = User.builder().userId(10L).name("호스트A").email("hostA@test.com").password("x").build();
        hostB = User.builder().userId(11L).name("호스트B").email("hostB@test.com").password("x").build();
    }

    private HostService hostServiceOf(Long serviceId, User host, PostCategory category, String region,
                                       String description, int price, int capacity) {
        HostService hs = HostService.builder()
                .serviceId(serviceId)
                .host(host)
                .title("테스트 서비스 " + serviceId)
                .description(description)
                .region(region)
                .category(category)
                .build();
        ServiceOption option = ServiceOption.builder()
                .optionId(serviceId * 100)
                .hostService(hs)
                .name("기본 옵션")
                .price(price)
                .capacity(capacity)
                .build();
        hs.getOptions().add(option);
        return hs;
    }

    // ✅ save() 호출 시 넘어온 필드를 그대로 들고 matchRequestId만 채워서 돌려주는 목업
    private void stubMatchRequestSave() {
        given(matchRequestRepository.save(any(MatchRequest.class))).willAnswer(invocation -> {
            MatchRequest arg = invocation.getArgument(0);
            return MatchRequest.builder()
                    .matchRequestId(99L)
                    .guest(arg.getGuest())
                    .query(arg.getQuery())
                    .region(arg.getRegion())
                    .startDate(arg.getStartDate())
                    .endDate(arg.getEndDate())
                    .headcount(arg.getHeadcount())
                    .budgetMin(arg.getBudgetMin())
                    .budgetMax(arg.getBudgetMax())
                    .category(arg.getCategory())
                    .amenities(arg.getAmenities())
                    .build();
        });
    }

    @Test
    void search_throwsRateLimitedAndSkipsGptWhenOverLimit() {
        given(userRepository.findById(1L)).willReturn(Optional.of(guest));
        given(rateLimiter.tryAcquire(any())).willReturn(false);

        assertThatThrownBy(() -> matchService.search(1L, "아무 문장"))
                .isInstanceOf(CustomException.class)
                .extracting(e -> ((CustomException) e).getErrorCode())
                .isEqualTo(ErrorCode.MATCH_RATE_LIMITED);
        verify(openAiMatchParser, never()).parse(any());
    }

    @Test
    void search_ranksBetterMatchingServiceHigherAndExcludesServicesWithoutOptions() {
        // given
        ParsedCriteria criteria = new ParsedCriteria(
                "경기", null, null, 20, null, 1_000_000, PostCategory.PENSION, null, List.of("바베큐")
        );
        given(userRepository.findById(1L)).willReturn(Optional.of(guest));
        given(openAiMatchParser.parse("아무 문장")).willReturn(criteria);
        stubMatchRequestSave();

        HostService bestMatch = hostServiceOf(1L, hostA, PostCategory.PENSION, "경기 가평",
                "바베큐 가능한 펜션입니다", 40_000, 24);
        HostService wrongCategory = hostServiceOf(2L, hostB, PostCategory.CHARTER_BUS, "경기 가평",
                "전세 버스 대여 서비스입니다", 40_000, 24);
        HostService noOptions = HostService.builder()
                .serviceId(3L).host(hostA).title("옵션 없는 서비스")
                .region("경기 가평").category(PostCategory.PENSION).build();

        given(hostServiceRepository.findAll()).willReturn(List.of(bestMatch, wrongCategory, noOptions));
        given(reviewRepository.findAverageRatingByHostId(10L)).willReturn(4.8);

        // when
        MatchSearchResponse response = matchService.search(1L, "아무 문장");

        // then
        assertThat(response.matchRequestId()).isEqualTo(99L);
        assertThat(response.parsedCriteria()).isEqualTo(criteria);
        // 옵션이 없는 서비스는 결과에서 아예 빠짐
        assertThat(response.results()).extracting("serviceId").doesNotContain(3L);
        // 카테고리를 지정했으면 다른 카테고리(전세 버스)는 지역/인원/예산이 맞아도 결과에서 제외
        assertThat(response.results()).extracting("serviceId").containsExactly(1L);
    }

    // "가평 펜션"으로 찾았는데 청주 펜션이 나오던 문제의 회귀 테스트 — 지역을 말하면 그 지역만 후보로 남긴다
    @Test
    void search_withRegion_excludesServicesOfOtherRegions() {
        ParsedCriteria criteria = new ParsedCriteria(
                "경기도 가평", null, null, null, null, null, PostCategory.PENSION, null, List.of()
        );
        given(userRepository.findById(1L)).willReturn(Optional.of(guest));
        given(openAiMatchParser.parse(any())).willReturn(criteria);
        stubMatchRequestSave();

        HostService gapyeong = hostServiceOf(1L, hostA, PostCategory.PENSION, "경기 가평군", "설명", 100_000, 10);
        HostService cheongju = hostServiceOf(2L, hostA, PostCategory.PENSION, "충북 청주", "설명", 100_000, 10);
        HostService suwon = hostServiceOf(3L, hostA, PostCategory.PENSION, "경기 수원시", "설명", 100_000, 10);
        HostService noRegion = hostServiceOf(4L, hostA, PostCategory.PENSION, null, "설명", 100_000, 10);
        given(hostServiceRepository.findAll()).willReturn(List.of(cheongju, suwon, noRegion, gapyeong));
        given(reviewRepository.findAverageRatingByHostId(10L)).willReturn(null);

        MatchSearchResponse response = matchService.search(1L, "가평 펜션");

        assertThat(response.results()).extracting("serviceId").containsExactly(1L);
    }

    @Test
    void search_withNearbyExpression_stillExcludesOtherRegions() {
        // "대전 근처"라고 해도 지역은 만족하지 못하면 무조건 제외 (넓혀서 보여주지 않음)
        ParsedCriteria criteria = new ParsedCriteria(
                "대전", null, null, null, null, null, PostCategory.PENSION, null, List.of()
        );
        given(userRepository.findById(1L)).willReturn(Optional.of(guest));
        given(openAiMatchParser.parse(any())).willReturn(criteria);
        stubMatchRequestSave();

        HostService daejeon = hostServiceOf(1L, hostA, PostCategory.PENSION, "대전 유성구", "설명", 100_000, 10);
        HostService cheongju = hostServiceOf(2L, hostA, PostCategory.PENSION, "충북 청주", "설명", 100_000, 10);
        given(hostServiceRepository.findAll()).willReturn(List.of(cheongju, daejeon));
        given(reviewRepository.findAverageRatingByHostId(10L)).willReturn(null);

        MatchSearchResponse response = matchService.search(1L, "대전 근처 펜션");

        assertThat(response.results()).extracting("serviceId").containsExactly(1L);
        assertThat(response.results().get(0).matchedKeywords()).contains("대전");
    }

    @Test
    void search_returnsMatchPercentAndKeywordsPerService() {
        ParsedCriteria criteria = new ParsedCriteria(
                "가평", null, null, 10, null, 1_000_000, PostCategory.PENSION, null, List.of("바비큐", "노래방")
        );
        given(userRepository.findById(1L)).willReturn(Optional.of(guest));
        given(openAiMatchParser.parse(any())).willReturn(criteria);
        stubMatchRequestSave();

        // 바베큐는 있고(표기가 달라도 일치) 노래방은 없는 서비스
        HostService hs = hostServiceOf(1L, hostA, PostCategory.PENSION, "경기 가평군", "바베큐장 가능", 100_000, 10);
        given(hostServiceRepository.findAll()).willReturn(List.of(hs));
        given(reviewRepository.findAverageRatingByHostId(10L)).willReturn(null);

        MatchResultItem item = matchService.search(1L, "가평 펜션").results().get(0);

        assertThat(item.matchedKeywords()).containsExactly("펜션", "가평", "10명 수용", "예산 이내", "바비큐");
        assertThat(item.missedKeywords()).containsExactly("노래방");
        assertThat(item.matchPercent()).isEqualTo(83); // 6개 중 5개
    }

    @Test
    void search_withoutCategory_returnsServicesOfEveryCategoryRankedByScore() {
        ParsedCriteria criteria = new ParsedCriteria(
                "경기", null, null, 20, null, 1_000_000, null, null, List.of("바베큐")
        );
        given(userRepository.findById(1L)).willReturn(Optional.of(guest));
        given(openAiMatchParser.parse("아무 문장")).willReturn(criteria);
        stubMatchRequestSave();

        HostService pension = hostServiceOf(1L, hostA, PostCategory.PENSION, "경기 가평",
                "바베큐 가능한 펜션입니다", 40_000, 24);
        HostService bus = hostServiceOf(2L, hostB, PostCategory.CHARTER_BUS, "경기 가평",
                "전세 버스 대여 서비스입니다", 40_000, 24);
        HostService uncategorized = hostServiceOf(3L, hostB, null, "경기 가평",
                "분류 없는 서비스입니다", 40_000, 24);
        given(hostServiceRepository.findAll()).willReturn(List.of(bus, uncategorized, pension));
        given(reviewRepository.findAverageRatingByHostId(10L)).willReturn(null);
        given(reviewRepository.findAverageRatingByHostId(11L)).willReturn(null);

        MatchSearchResponse response = matchService.search(1L, "아무 문장");

        // 카테고리를 지정하지 않으면 필터 없이 전부 후보 — 시설 키워드가 맞은 펜션이 1등
        assertThat(response.results()).hasSize(3);
        assertThat(response.results().get(0).serviceId()).isEqualTo(1L);
    }

    @Test
    void search_withCategory_excludesServicesWithoutCategory() {
        ParsedCriteria criteria = new ParsedCriteria(
                "경기", null, null, 20, null, 1_000_000, PostCategory.PENSION, null, List.of()
        );
        given(userRepository.findById(1L)).willReturn(Optional.of(guest));
        given(openAiMatchParser.parse(any())).willReturn(criteria);
        stubMatchRequestSave();

        HostService uncategorized = hostServiceOf(1L, hostA, null, "경기 가평", "설명", 40_000, 24);
        given(hostServiceRepository.findAll()).willReturn(List.of(uncategorized));

        MatchSearchResponse response = matchService.search(1L, "아무 문장");

        assertThat(response.results()).isEmpty();
    }

    @Test
    void search_withLodgingGroup_includesEveryLodgingCategoryAndExcludesOthers() {
        ParsedCriteria criteria = new ParsedCriteria(
                "경기", null, null, 20, null, 1_000_000, null, CategoryGroup.LODGING, List.of()
        );
        given(userRepository.findById(1L)).willReturn(Optional.of(guest));
        given(openAiMatchParser.parse(any())).willReturn(criteria);
        stubMatchRequestSave();

        HostService pension = hostServiceOf(1L, hostA, PostCategory.PENSION, "경기 가평", "설명", 40_000, 24);
        HostService bus = hostServiceOf(2L, hostB, PostCategory.CHARTER_BUS, "경기 가평", "설명", 40_000, 24);
        HostService uncategorized = hostServiceOf(3L, hostB, null, "경기 가평", "설명", 40_000, 24);
        given(hostServiceRepository.findAll()).willReturn(List.of(pension, bus, uncategorized));
        given(reviewRepository.findAverageRatingByHostId(10L)).willReturn(null);

        MatchSearchResponse response = matchService.search(1L, "아무 문장");

        // 숙박 그룹에 속한 카테고리만 통과
        assertThat(response.results()).extracting("serviceId").containsExactly(1L);
    }

    @Test
    void search_specificCategoryTakesPrecedenceOverGroup() {
        ParsedCriteria criteria = new ParsedCriteria(
                "경기", null, null, 20, null, 1_000_000, PostCategory.CHARTER_BUS, CategoryGroup.LODGING, List.of()
        );

        assertThat(criteria.matchesCategory(PostCategory.CHARTER_BUS)).isTrue();
        assertThat(criteria.matchesCategory(PostCategory.PENSION)).isFalse();
    }

    @Test
    void search_excludesServiceWhenScoreIsZeroOrBelow() {
        ParsedCriteria criteria = new ParsedCriteria(
                null, null, null, 100, null, 10_000, null, null, List.of()
        );
        given(userRepository.findById(1L)).willReturn(Optional.of(guest));
        given(openAiMatchParser.parse(any())).willReturn(criteria);
        stubMatchRequestSave();

        // 인원 부족, 예산 초과 — 카테고리 미지정 가산(+10)을 빼면 전부 감점 요인뿐이라 총점이 0 이하가 되어야 함 (지역은 이제 점수 전에 걸러지므로 조건에서 뺌)
        HostService poorMatch = hostServiceOf(1L, hostA, PostCategory.PENSION, "강원 인제",
                "설명", 500_000, 10);
        given(hostServiceRepository.findAll()).willReturn(List.of(poorMatch));
        given(reviewRepository.findAverageRatingByHostId(10L)).willReturn(null);

        MatchSearchResponse response = matchService.search(1L, "아무 문장");

        assertThat(response.results()).isEmpty();
    }

    @Test
    void search_returnsEstimatedTotalAndPerPersonByCategoryBasis() {
        ParsedCriteria criteria = new ParsedCriteria(
                "경기", LocalDate.of(2026, 10, 15), LocalDate.of(2026, 10, 17), 20, null, 1_000_000,
                PostCategory.PENSION, null, List.of()
        );
        given(userRepository.findById(1L)).willReturn(Optional.of(guest));
        given(openAiMatchParser.parse(any())).willReturn(criteria);
        stubMatchRequestSave();

        // 객실 20만원/1박, 10명 수용 -> 20명 2박이면 객실 2개 x 2박 = 80만원
        HostService pension = hostServiceOf(1L, hostA, PostCategory.PENSION, "경기 가평", "설명", 200_000, 10);
        given(hostServiceRepository.findAll()).willReturn(List.of(pension));
        given(reviewRepository.findAverageRatingByHostId(10L)).willReturn(null);

        MatchResultItem item = matchService.search(1L, "아무 문장").results().get(0);

        assertThat(item.price()).isEqualTo(200_000);
        assertThat(item.priceBasis()).isEqualTo("PER_ROOM_PER_NIGHT");
        assertThat(item.estimatedTotal()).isEqualTo(800_000);
        assertThat(item.estimatedPerPerson()).isEqualTo(40_000);
    }

    @Test
    void search_penalizesInsufficientCapacityOnlyForNonScalableCategories() {
        ParsedCriteria criteria = new ParsedCriteria(
                "경기", null, null, 20, null, null, null, null, List.of()
        );
        given(userRepository.findById(1L)).willReturn(Optional.of(guest));
        given(openAiMatchParser.parse(any())).willReturn(criteria);
        stubMatchRequestSave();

        // 같은 조건(수용 10명 < 20명)인데 펜션은 객실을 늘려 해결 가능, 워크숍 장소는 불가능
        HostService pension = hostServiceOf(1L, hostA, PostCategory.PENSION, "경기 가평", "설명", 100_000, 10);
        HostService workshop = hostServiceOf(2L, hostB, PostCategory.WORKSHOP, "경기 가평", "설명", 100_000, 10);
        given(hostServiceRepository.findAll()).willReturn(List.of(workshop, pension));
        given(reviewRepository.findAverageRatingByHostId(10L)).willReturn(null);
        given(reviewRepository.findAverageRatingByHostId(11L)).willReturn(null);

        MatchSearchResponse response = matchService.search(1L, "아무 문장");

        assertThat(response.results()).extracting("serviceId").containsExactly(1L, 2L);
        assertThat(response.results().get(0).score() - response.results().get(1).score()).isEqualTo(15);
    }

    @Test
    void search_excludesServiceWhoseOptionsAreAllReservedInTheRequestedPeriod() {
        ParsedCriteria criteria = new ParsedCriteria(
                "경기", LocalDate.of(2026, 10, 15), LocalDate.of(2026, 10, 17), 10, null, null,
                PostCategory.PENSION, null, List.of()
        );
        given(userRepository.findById(1L)).willReturn(Optional.of(guest));
        given(openAiMatchParser.parse(any())).willReturn(criteria);
        stubMatchRequestSave();

        HostService reserved = hostServiceOf(1L, hostA, PostCategory.PENSION, "경기 가평", "설명", 100_000, 10);
        HostService free = hostServiceOf(2L, hostB, PostCategory.PENSION, "경기 가평", "설명", 100_000, 10);
        given(hostServiceRepository.findAll()).willReturn(List.of(reserved, free));
        given(reviewRepository.findAverageRatingByHostId(11L)).willReturn(null);

        // 서비스 1의 옵션에 요청 기간과 겹치는 예약이 있음 (16~18일, 대기/확정 상태는 조회 쿼리가 보장)
        Reservation overlapping = Reservation.builder()
                .serviceOption(reserved.getOptions().get(0))
                .startDate(LocalDate.of(2026, 10, 16)).endDate(LocalDate.of(2026, 10, 18))
                .build();
        given(reservationRepository.findActiveOverlapping(any(), any(), eq(LocalDate.of(2026, 10, 15)), eq(LocalDate.of(2026, 10, 17))))
                .willReturn(List.of(overlapping));

        MatchSearchResponse response = matchService.search(1L, "아무 문장");

        assertThat(response.results()).extracting("serviceId").containsExactly(2L);
    }

    @Test
    void search_withoutDates_doesNotQueryReservations() {
        ParsedCriteria criteria = new ParsedCriteria(
                "경기", null, null, 10, null, null, PostCategory.PENSION, null, List.of()
        );
        given(userRepository.findById(1L)).willReturn(Optional.of(guest));
        given(openAiMatchParser.parse(any())).willReturn(criteria);
        stubMatchRequestSave();

        HostService pension = hostServiceOf(1L, hostA, PostCategory.PENSION, "경기 가평", "설명", 100_000, 10);
        given(hostServiceRepository.findAll()).willReturn(List.of(pension));
        given(reviewRepository.findAverageRatingByHostId(10L)).willReturn(null);

        MatchSearchResponse response = matchService.search(1L, "아무 문장");

        assertThat(response.results()).hasSize(1);
        verify(reservationRepository, never()).findActiveOverlapping(any(), any(), any(), any());
    }

    // 조건 점수가 같은 서비스끼리는 리뷰 점수가 높은 쪽이 먼저 — 리뷰 1개짜리 만점보다 리뷰 많은 높은 평점이 앞선다
    @Test
    void search_withEqualConditions_ranksByReviewScore() {
        ParsedCriteria criteria = new ParsedCriteria(
                "경기", null, null, 10, null, null, PostCategory.PENSION, null, List.of()
        );
        given(userRepository.findById(1L)).willReturn(Optional.of(guest));
        given(openAiMatchParser.parse(any())).willReturn(criteria);
        stubMatchRequestSave();

        HostService oneReview = hostServiceOf(1L, hostA, PostCategory.PENSION, "경기 가평", "설명", 100_000, 10);
        HostService manyReviews = hostServiceOf(2L, hostB, PostCategory.PENSION, "경기 가평", "설명", 100_000, 10);
        given(hostServiceRepository.findAll()).willReturn(List.of(oneReview, manyReviews));
        given(reviewRepository.findAverageRatingByHostId(10L)).willReturn(5.0);
        given(reviewRepository.countByHost_UserId(10L)).willReturn(1L);
        given(reviewRepository.findAverageRatingByHostId(11L)).willReturn(4.7);
        given(reviewRepository.countByHost_UserId(11L)).willReturn(50L);

        MatchSearchResponse response = matchService.search(1L, "아무 문장");

        assertThat(response.results()).extracting("serviceId").containsExactly(2L, 1L);
        // 두 서비스의 조건 점수는 같다 — 리뷰가 점수에 더해지지 않는다
        assertThat(response.results().get(0).score()).isEqualTo(response.results().get(1).score());
    }

    // 리뷰 점수는 조건 점수를 이기지 못한다 — 조건이 더 맞는 서비스는 평점이 낮아도 앞선다
    @Test
    void search_reviewScoreDoesNotOverrideBetterConditionMatch() {
        ParsedCriteria criteria = new ParsedCriteria(
                "경기", null, null, 10, null, null, PostCategory.PENSION, null, List.of("바베큐")
        );
        given(userRepository.findById(1L)).willReturn(Optional.of(guest));
        given(openAiMatchParser.parse(any())).willReturn(criteria);
        stubMatchRequestSave();

        HostService betterMatch = hostServiceOf(1L, hostA, PostCategory.PENSION, "경기 가평", "바베큐 가능한 펜션", 100_000, 10);
        HostService betterReviews = hostServiceOf(2L, hostB, PostCategory.PENSION, "경기 가평", "조용한 펜션", 100_000, 10);
        given(hostServiceRepository.findAll()).willReturn(List.of(betterReviews, betterMatch));
        given(reviewRepository.findAverageRatingByHostId(10L)).willReturn(3.0);
        given(reviewRepository.countByHost_UserId(10L)).willReturn(20L);
        given(reviewRepository.findAverageRatingByHostId(11L)).willReturn(5.0);
        given(reviewRepository.countByHost_UserId(11L)).willReturn(100L);

        MatchSearchResponse response = matchService.search(1L, "아무 문장");

        assertThat(response.results()).extracting("serviceId").containsExactly(1L, 2L);
    }

    @Test
    void notifyHosts_sendsNotificationOnlyForExistingServicesAndSkipsMissingOnes() {
        MatchRequest matchRequest = MatchRequest.builder().matchRequestId(5L).guest(guest).query("q").build();
        given(matchRequestRepository.findById(5L)).willReturn(Optional.of(matchRequest));

        HostService serviceA = hostServiceOf(100L, hostA, PostCategory.PENSION, "경기", "설명", 10_000, 10);
        HostService serviceB = hostServiceOf(200L, hostB, PostCategory.PENSION, "경기", "설명", 10_000, 10);
        given(hostServiceRepository.findById(100L)).willReturn(Optional.of(serviceA));
        given(hostServiceRepository.findById(200L)).willReturn(Optional.of(serviceB));
        given(hostServiceRepository.findById(300L)).willReturn(Optional.empty()); // 존재하지 않는 서비스

        NotifyHostsResponse response = matchService.notifyHosts(1L, 5L, List.of(100L, 200L, 300L));

        assertThat(response.notifiedCount()).isEqualTo(2);
        verify(notificationService, times(2)).send(any(User.class), eq(NotificationType.HOST_INTEREST_RECEIVED), any());
        verify(notificationService).send(eq(hostA), eq(NotificationType.HOST_INTEREST_RECEIVED), any());
        verify(notificationService).send(eq(hostB), eq(NotificationType.HOST_INTEREST_RECEIVED), any());
    }

    @Test
    void notifyHosts_throwsWhenCallerIsNotTheOriginalRequester() {
        MatchRequest matchRequest = MatchRequest.builder().matchRequestId(5L).guest(guest).query("q").build();
        given(matchRequestRepository.findById(5L)).willReturn(Optional.of(matchRequest));

        assertThatThrownBy(() -> matchService.notifyHosts(999L, 5L, List.of(100L)))
                .isInstanceOf(CustomException.class)
                .extracting(e -> ((CustomException) e).getErrorCode())
                .isEqualTo(ErrorCode.MATCH_REQUEST_NOT_OWNER);

        verify(notificationService, never()).send(any(), any(), any());
    }

    @Test
    void notifyHosts_throwsWhenMatchRequestDoesNotExist() {
        given(matchRequestRepository.findById(anyLong())).willReturn(Optional.empty());

        assertThatThrownBy(() -> matchService.notifyHosts(1L, 999L, List.of(100L)))
                .isInstanceOf(CustomException.class)
                .extracting(e -> ((CustomException) e).getErrorCode())
                .isEqualTo(ErrorCode.MATCH_REQUEST_NOT_FOUND);
    }
}
