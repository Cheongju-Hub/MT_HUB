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
import com.example.mthub.post.entity.PriceBasis;
import com.example.mthub.reservation.entity.Reservation;
import com.example.mthub.reservation.entity.ReservationStatus;
import com.example.mthub.reservation.repository.ReservationRepository;
import com.example.mthub.review.repository.ReviewRepository;
import com.example.mthub.service.entity.HostService;
import com.example.mthub.service.entity.ServiceOption;
import com.example.mthub.service.repository.HostServiceRepository;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;
import java.util.stream.Stream;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class MatchService {

    private final OpenAiMatchParser openAiMatchParser;
    private final AiPickRateLimiter rateLimiter;
    private final MatchRequestRepository matchRequestRepository;
    private final HostServiceRepository hostServiceRepository;
    private final ReviewRepository reviewRepository;
    private final UserRepository userRepository;
    private final NotificationService notificationService;
    private final ReservationRepository reservationRepository;

    private static final List<ReservationStatus> ACTIVE_STATUSES =
            List.of(ReservationStatus.PENDING, ReservationStatus.CONFIRMED);

    @Transactional
    public MatchSearchResponse search(Long guestId, String query) {
        User guest = userRepository.findById(guestId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));

        // 이 경로는 GPT 분석이 필수라 대체 경로가 없다 — 한도를 넘으면 비용이 새지 않게 막는다
        if (!rateLimiter.tryAcquire(guestId)) {
            throw new CustomException(ErrorCode.MATCH_RATE_LIMITED);
        }
        return searchWith(guest, query, openAiMatchParser.parse(query));
    }

    // ✅ 이미 정리된 조건으로 매칭 — /matching/search 와 /ai-pick/matches 가 같은 점수 계산을 공유
    @Transactional
    public MatchSearchResponse searchWith(User guest, String query, ParsedCriteria criteria) {
        MatchRequest saved = matchRequestRepository.save(MatchRequest.builder()
                .guest(guest)
                .query(query)
                .region(criteria.region())
                .startDate(criteria.startDate())
                .endDate(criteria.endDate())
                .headcount(criteria.headcount())
                .budgetMin(criteria.budgetMin())
                .budgetMax(criteria.budgetMax())
                .category(criteria.category())
                .categoryGroup(criteria.categoryGroup())
                .amenities(criteria.amenitiesAsCsv())
                .build());

        List<HostService> candidates = hostServiceRepository.findAll().stream()
                .filter(hs -> !hs.getOptions().isEmpty())
                .filter(hs -> criteria.matchesCategory(hs.getCategory()))
                .filter(hs -> regionAllowed(hs, criteria))
                .toList();
        Map<Long, List<Reservation>> activeByOption = findActiveReservationsByOption(candidates, criteria);

        List<MatchResultItem> results = candidates.stream()
                // 날짜가 있으면 그 기간에 이용 가능한 옵션이 하나도 없는 서비스는 점수와 무관하게 제외
                .flatMap(hs -> {
                    List<ServiceOption> available = availableOptions(hs, criteria, activeByOption);
                    return available.isEmpty() ? Stream.<Scored>empty() : Stream.of(scoreService(hs, criteria, available));
                })
                .filter(scored -> scored.score() > 0)
                // 조건 점수가 같으면 리뷰 점수, 그것도 같으면 리뷰가 많은 순, 마지막으로 서비스 번호 순 (항상 같은 순서가 나오도록)
                .sorted(Comparator.comparingInt(Scored::score).reversed()
                        .thenComparing(Comparator.comparingDouble(Scored::reviewScore).reversed())
                        .thenComparing(Comparator.comparingLong(Scored::reviewCount).reversed())
                        .thenComparing(s -> s.hostService().getServiceId()))
                .map(Scored::toItem)
                .toList();

        return new MatchSearchResponse(saved.getMatchRequestId(), criteria, results);
    }

    @Transactional
    public NotifyHostsResponse notifyHosts(Long guestId, Long matchRequestId, List<Long> serviceIds) {
        MatchRequest matchRequest = matchRequestRepository.findById(matchRequestId)
                .orElseThrow(() -> new CustomException(ErrorCode.MATCH_REQUEST_NOT_FOUND));
        if (!matchRequest.getGuest().getUserId().equals(guestId)) {
            throw new CustomException(ErrorCode.MATCH_REQUEST_NOT_OWNER);
        }

        String guestName = matchRequest.getGuest().getName();
        int notified = 0;
        for (Long serviceId : serviceIds) {
            HostService hs = hostServiceRepository.findById(serviceId).orElse(null);
            if (hs == null) continue;
            notificationService.send(
                    hs.getHost(),
                    NotificationType.HOST_INTEREST_RECEIVED,
                    guestName + "님이 '" + hs.getTitle() + "' 서비스에 관심을 보였어요! 지금 확인하고 게스트와 매칭을 시작해보세요"
            );
            notified++;
        }
        return new NotifyHostsResponse(notified);
    }

    private Scored scoreService(HostService hs, ParsedCriteria criteria, List<ServiceOption> options) {
        int score = 0;

        // 카테고리/그룹을 지정했다면 search()에서 조건에 맞는 서비스만 통과시킨 상태 — 지정 안 한 경우보다 가산
        score += criteria.hasCategoryFilter() ? 40 : 10;

        boolean regionMatched = criteria.region() != null && RegionMatcher.matches(criteria.region(), hs.getRegion());
        if (regionMatched) {
            score += 30;
        }

        ServiceOption best = pickBestOption(hs, options, criteria);
        Integer estimatedTotal = null;
        if (best != null) {
            estimatedTotal = estimateTotal(hs, best, criteria);
            boolean scalable = hs.getCategory() != null && hs.getCategory().getPriceBasis().scalesWithCapacity();

            if (criteria.headcount() != null) {
                if (best.getCapacity() != null && best.getCapacity() >= criteria.headcount()) {
                    score += 20;
                } else if (!scalable) {
                    // 객실/차량은 여러 개 잡아서 해결되므로 감점 없음, 장소/식당은 수용 인원 부족이 곧 감점
                    score -= 15;
                }
            }
            Integer max = criteria.budgetMax();
            if (max != null) {
                if (estimatedTotal <= max) {
                    score += 20;
                } else {
                    double overRatio = (estimatedTotal - max) / (double) max;
                    score -= (int) Math.min(30, overRatio * 30);
                }
            }
        }

        if (criteria.amenities() != null && !criteria.amenities().isEmpty()) {
            // 서비스 소개뿐 아니라 옵션 이름/설명까지, "바비큐"와 "바베큐장"처럼 같은 뜻의 표기도 일치로 본다
            String text = KeywordEvaluator.searchableText(hs);
            for (String amenity : criteria.amenities()) {
                if (AmenityMatcher.matches(amenity, text)) {
                    score += 8;
                }
            }
        }

        // 리뷰는 조건 점수에 더하지 않는다 — 조건 점수가 같은 서비스끼리만 리뷰 점수로 순서를 정한다 (정렬은 search 에서)
        Double avgRating = reviewRepository.findAverageRatingByHostId(hs.getHost().getUserId());
        long reviewCount = avgRating == null ? 0 : reviewRepository.countByHost_UserId(hs.getHost().getUserId());
        double reviewScore = ReviewScore.of(avgRating, reviewCount);

        KeywordEvaluator.Result keywords = KeywordEvaluator.evaluate(hs, best, criteria, estimatedTotal, regionMatched);
        return new Scored(hs, best, avgRating, score, reviewScore, reviewCount, estimatedTotal, criteria.headcount(), keywords);
    }

    // ✅ 지역을 말했다면 그 지역의 서비스만 후보로 남긴다 — 카테고리, 날짜(이용 가능 여부)와 같이 만족하지 못하면 무조건 제외
    // ("대전 근처"처럼 말해도 대전이라는 지역 이름으로만 비교하고, 서비스 지역이 비어 있으면 확인할 수 없으니 제외)
    private boolean regionAllowed(HostService hs, ParsedCriteria criteria) {
        String region = criteria.region();
        if (region == null || region.isBlank()) return true;
        return RegionMatcher.matches(region, hs.getRegion());
    }

    // ✅ 요청 기간과 겹치는 진행 중(대기/확정) 예약이 있는 옵션은 이용 불가 — 옵션 1개를 1단위로 보며, 같은 옵션이 여러 개인 경우(재고)는 아직 고려하지 않음
    private Map<Long, List<Reservation>> findActiveReservationsByOption(List<HostService> candidates, ParsedCriteria criteria) {
        if (criteria.startDate() == null || candidates.isEmpty()) return Map.of();

        List<Long> optionIds = candidates.stream()
                .flatMap(hs -> hs.getOptions().stream())
                .map(ServiceOption::getOptionId)
                .toList();
        LocalDate end = criteria.endDate() != null && criteria.endDate().isAfter(criteria.startDate())
                ? criteria.endDate() : criteria.startDate();
        return reservationRepository
                .findActiveOverlapping(optionIds, ACTIVE_STATUSES, criteria.startDate(), end).stream()
                .collect(Collectors.groupingBy(r -> r.getServiceOption().getOptionId()));
    }

    private List<ServiceOption> availableOptions(HostService hs, ParsedCriteria criteria,
                                                 Map<Long, List<Reservation>> activeByOption) {
        if (criteria.startDate() == null) return hs.getOptions();

        PriceBasis basis = hs.getCategory() != null ? hs.getCategory().getPriceBasis() : null;
        return hs.getOptions().stream()
                .filter(o -> activeByOption.getOrDefault(o.getOptionId(), List.of()).stream()
                        .noneMatch(r -> DateAvailability.overlaps(basis, criteria.startDate(), criteria.endDate(),
                                r.getStartDate(), r.getEndDate())))
                .toList();
    }

    private int estimateTotal(HostService hs, ServiceOption option, ParsedCriteria criteria) {
        return PriceEstimator.estimateTotal(
                hs.getCategory() != null ? hs.getCategory().getPriceBasis() : null,
                option.getPrice(),
                option.getCapacity() == null ? 0 : option.getCapacity(),
                criteria.headcount(), criteria.startDate(), criteria.endDate());
    }

    // ✅ 예상 총액이 가장 낮은 옵션을 추천 — 객실/차량 계열은 인원 수용에 필요한 수량까지 총액에 반영됨
    // 장소/식당 계열은 인원을 수용하는 옵션이 있으면 그중에서만 고르고, 없으면 수용 인원이 가장 큰 옵션으로 대체
    private ServiceOption pickBestOption(HostService hs, List<ServiceOption> options, ParsedCriteria criteria) {
        if (options == null || options.isEmpty()) return null;

        Comparator<ServiceOption> byTotal = Comparator.comparingInt(o -> estimateTotal(hs, o, criteria));
        boolean scalable = hs.getCategory() != null && hs.getCategory().getPriceBasis().scalesWithCapacity();
        Integer headcount = criteria.headcount();
        if (scalable || headcount == null) {
            return options.stream().min(byTotal).orElse(null);
        }
        return options.stream()
                .filter(o -> o.getCapacity() != null && o.getCapacity() >= headcount)
                .min(byTotal)
                .orElseGet(() -> options.stream()
                        .max(Comparator.comparing(o -> o.getCapacity() == null ? 0 : o.getCapacity()))
                        .orElse(null));
    }

    private record Scored(HostService hostService, ServiceOption bestOption, Double avgRating, int score,
                          double reviewScore, long reviewCount, Integer estimatedTotal, Integer headcount, KeywordEvaluator.Result keywords) {
        MatchResultItem toItem() {
            return MatchResultItem.of(hostService, bestOption, avgRating, score, estimatedTotal, headcount,
                    keywords.percent(), keywords.matched(), keywords.missed());
        }
    }
}
