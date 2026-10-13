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
import com.example.mthub.review.repository.ReviewRepository;
import com.example.mthub.service.entity.HostService;
import com.example.mthub.service.entity.ServiceOption;
import com.example.mthub.service.repository.HostServiceRepository;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.Comparator;
import java.util.List;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class MatchService {

    private final OpenAiMatchParser openAiMatchParser;
    private final MatchRequestRepository matchRequestRepository;
    private final HostServiceRepository hostServiceRepository;
    private final ReviewRepository reviewRepository;
    private final UserRepository userRepository;
    private final NotificationService notificationService;

    @Transactional
    public MatchSearchResponse search(Long guestId, String query) {
        User guest = userRepository.findById(guestId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));

        ParsedCriteria criteria = openAiMatchParser.parse(query);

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

        List<MatchResultItem> results = hostServiceRepository.findAll().stream()
                .filter(hs -> !hs.getOptions().isEmpty())
                .filter(hs -> criteria.matchesCategory(hs.getCategory()))
                .map(hs -> scoreService(hs, criteria))
                .filter(scored -> scored.score() > 0)
                .sorted(Comparator.comparingInt(Scored::score).reversed())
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

    private Scored scoreService(HostService hs, ParsedCriteria criteria) {
        int score = 0;

        // 카테고리/그룹을 지정했다면 search()에서 조건에 맞는 서비스만 통과시킨 상태 — 지정 안 한 경우보다 가산
        score += criteria.hasCategoryFilter() ? 40 : 10;

        if (criteria.region() != null && hs.getRegion() != null) {
            String r = criteria.region().replace("도", "").replace("특별시", "").replace("광역시", "");
            if (!r.isBlank() && (hs.getRegion().contains(r) || r.contains(hs.getRegion()))) {
                score += 30;
            }
        }

        ServiceOption best = pickBestOption(hs, criteria);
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
            String haystack = ((hs.getTitle() == null ? "" : hs.getTitle()) + " "
                    + (hs.getDescription() == null ? "" : hs.getDescription())).toLowerCase();
            for (String amenity : criteria.amenities()) {
                if (amenity != null && !amenity.isBlank() && haystack.contains(amenity.toLowerCase())) {
                    score += 8;
                }
            }
        }

        Double avgRating = reviewRepository.findAverageRatingByHostId(hs.getHost().getUserId());
        if (avgRating != null) {
            score += (int) Math.round(avgRating * 4);
        }

        return new Scored(hs, best, avgRating, score, estimatedTotal, criteria.headcount());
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
    private ServiceOption pickBestOption(HostService hs, ParsedCriteria criteria) {
        List<ServiceOption> options = hs.getOptions();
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
                          Integer estimatedTotal, Integer headcount) {
        MatchResultItem toItem() {
            return MatchResultItem.of(hostService, bestOption, avgRating, score, estimatedTotal, headcount);
        }
    }
}
