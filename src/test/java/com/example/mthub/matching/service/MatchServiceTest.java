package com.example.mthub.matching.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.matching.dto.MatchSearchResponse;
import com.example.mthub.matching.dto.NotifyHostsResponse;
import com.example.mthub.matching.dto.ParsedCriteria;
import com.example.mthub.matching.entity.MatchRequest;
import com.example.mthub.matching.repository.MatchRequestRepository;
import com.example.mthub.notification.entity.NotificationType;
import com.example.mthub.notification.service.NotificationService;
import com.example.mthub.post.entity.PostCategory;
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

    @InjectMocks
    private MatchService matchService;

    private User guest;
    private User hostA;
    private User hostB;

    @BeforeEach
    void setUp() {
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
    void search_ranksBetterMatchingServiceHigherAndExcludesServicesWithoutOptions() {
        // given
        ParsedCriteria criteria = new ParsedCriteria(
                "경기", null, null, 20, null, 1_000_000, "ACCOMMODATION", List.of("바베큐")
        );
        given(userRepository.findById(1L)).willReturn(Optional.of(guest));
        given(openAiMatchParser.parse("아무 문장")).willReturn(criteria);
        stubMatchRequestSave();

        HostService bestMatch = hostServiceOf(1L, hostA, PostCategory.ACCOMMODATION, "경기 가평",
                "바베큐 가능한 펜션입니다", 40_000, 24);
        HostService wrongCategory = hostServiceOf(2L, hostB, PostCategory.BUS, "경기 가평",
                "버스 대여 서비스입니다", 40_000, 24);
        HostService noOptions = HostService.builder()
                .serviceId(3L).host(hostA).title("옵션 없는 서비스")
                .region("경기 가평").category(PostCategory.ACCOMMODATION).build();

        given(hostServiceRepository.findAll()).willReturn(List.of(bestMatch, wrongCategory, noOptions));
        given(reviewRepository.findAverageRatingByHostId(10L)).willReturn(4.8);
        given(reviewRepository.findAverageRatingByHostId(11L)).willReturn(4.0);

        // when
        MatchSearchResponse response = matchService.search(1L, "아무 문장");

        // then
        assertThat(response.matchRequestId()).isEqualTo(99L);
        assertThat(response.parsedCriteria()).isEqualTo(criteria);
        // 옵션이 없는 서비스는 결과에서 아예 빠짐
        assertThat(response.results()).extracting("serviceId").doesNotContain(3L);
        // 카테고리+시설 키워드까지 맞은 쪽이 더 높은 점수로 1등
        assertThat(response.results()).hasSize(2);
        assertThat(response.results().get(0).serviceId()).isEqualTo(1L);
        assertThat(response.results().get(0).score()).isGreaterThan(response.results().get(1).score());
    }

    @Test
    void search_excludesServiceWhenScoreIsZeroOrBelow() {
        ParsedCriteria criteria = new ParsedCriteria(
                "제주", null, null, 100, null, 10_000, "CATERING", List.of()
        );
        given(userRepository.findById(1L)).willReturn(Optional.of(guest));
        given(openAiMatchParser.parse(any())).willReturn(criteria);
        stubMatchRequestSave();

        // 카테고리 불일치, 지역 불일치, 인원 부족, 예산 초과 — 전부 감점 요인뿐이라 총점이 0 이하가 되어야 함
        HostService poorMatch = hostServiceOf(1L, hostA, PostCategory.ACCOMMODATION, "강원 인제",
                "설명", 500_000, 10);
        given(hostServiceRepository.findAll()).willReturn(List.of(poorMatch));
        given(reviewRepository.findAverageRatingByHostId(10L)).willReturn(null);

        MatchSearchResponse response = matchService.search(1L, "아무 문장");

        assertThat(response.results()).isEmpty();
    }

    @Test
    void notifyHosts_sendsNotificationOnlyForExistingServicesAndSkipsMissingOnes() {
        MatchRequest matchRequest = MatchRequest.builder().matchRequestId(5L).guest(guest).query("q").build();
        given(matchRequestRepository.findById(5L)).willReturn(Optional.of(matchRequest));

        HostService serviceA = hostServiceOf(100L, hostA, PostCategory.ACCOMMODATION, "경기", "설명", 10_000, 10);
        HostService serviceB = hostServiceOf(200L, hostB, PostCategory.ACCOMMODATION, "경기", "설명", 10_000, 10);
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
