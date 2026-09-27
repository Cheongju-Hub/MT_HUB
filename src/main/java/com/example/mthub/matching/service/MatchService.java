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
                .amenities(criteria.amenitiesAsCsv())
                .build());

        List<MatchResultItem> results = hostServiceRepository.findAll().stream()
                .filter(hs -> !hs.getOptions().isEmpty())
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

        if (criteria.category() != null) {
            if (hs.getCategory() != null && hs.getCategory().name().equals(criteria.category())) {
                score += 40;
            }
        } else {
            score += 10;
        }

        if (criteria.region() != null && hs.getRegion() != null) {
            String r = criteria.region().replace("도", "").replace("특별시", "").replace("광역시", "");
            if (!r.isBlank() && (hs.getRegion().contains(r) || r.contains(hs.getRegion()))) {
                score += 30;
            }
        }

        ServiceOption best = pickBestOption(hs.getOptions(), criteria.headcount());
        if (best != null) {
            if (criteria.headcount() != null) {
                if (best.getCapacity() != null && best.getCapacity() >= criteria.headcount()) {
                    score += 20;
                } else {
                    score -= 15;
                }
            }
            Integer max = criteria.budgetMax();
            if (max != null && best.getPrice() != null) {
                if (best.getPrice() <= max) {
                    score += 20;
                } else {
                    double overRatio = (best.getPrice() - max) / (double) max;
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

        return new Scored(hs, best, avgRating, score);
    }

    // ✅ 인원 조건을 만족하면서 가장 저렴한 옵션을 우선 추천, 만족하는 옵션이 없으면 수용 인원이 가장 큰 옵션으로 대체
    private ServiceOption pickBestOption(List<ServiceOption> options, Integer headcount) {
        if (options == null || options.isEmpty()) return null;
        if (headcount == null) {
            return options.stream().min(Comparator.comparing(ServiceOption::getPrice)).orElse(null);
        }
        return options.stream()
                .filter(o -> o.getCapacity() != null && o.getCapacity() >= headcount)
                .min(Comparator.comparing(ServiceOption::getPrice))
                .orElseGet(() -> options.stream()
                        .max(Comparator.comparing(o -> o.getCapacity() == null ? 0 : o.getCapacity()))
                        .orElse(null));
    }

    private record Scored(HostService hostService, ServiceOption bestOption, Double avgRating, int score) {
        MatchResultItem toItem() {
            return MatchResultItem.of(hostService, bestOption, avgRating, score);
        }
    }
}
