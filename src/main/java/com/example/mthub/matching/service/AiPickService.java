package com.example.mthub.matching.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.matching.dto.AiPickMatchItem;
import com.example.mthub.matching.dto.AiPickMatchRequest;
import com.example.mthub.matching.dto.AiPickNotifyRequest;
import com.example.mthub.matching.dto.AiPickNotifyResponse;
import com.example.mthub.matching.dto.MatchResultItem;
import com.example.mthub.matching.dto.ParsedCriteria;
import com.example.mthub.notification.entity.NotificationType;
import com.example.mthub.notification.service.NotificationService;
import com.example.mthub.review.repository.ReviewRepository;
import com.example.mthub.service.entity.HostService;
import com.example.mthub.service.entity.ServiceOption;
import com.example.mthub.service.repository.HostServiceRepository;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.function.Function;
import java.util.stream.Collectors;

// ✅ 프론트 AI 픽 화면(docs/ai_pick_api.md)이 쓰는 API — 점수 계산은 기존 추천 매칭(MatchService)을 그대로 쓰고,
// 요청/응답 형태만 프론트 명세에 맞춘다
@Slf4j
@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class AiPickService {

    private static final int MAX_RESULTS = 12;
    // 카테고리 40 + 지역 30 + 수용 인원 20 + 예산 20 (시설 키워드 가산은 제외한 기본 만점) — 점수를 0~1 로 줄일 때의 기준
    // 리뷰는 점수에 더하지 않고, 점수가 같은 서비스끼리의 순서를 정하는 데만 쓴다
    private static final double BASE_MAX_SCORE = 110.0;

    private final MatchService matchService;
    private final OpenAiMatchParser openAiMatchParser;
    private final AiPickRateLimiter rateLimiter;
    private final UserRepository userRepository;
    private final HostServiceRepository hostServiceRepository;
    private final ReviewRepository reviewRepository;
    private final NotificationService notificationService;

    @Transactional
    public List<AiPickMatchItem> matches(Long guestId, AiPickMatchRequest request) {
        User guest = getUser(guestId);

        // GPT 로 문장을 분석하고, 키가 없거나 분석에 실패하거나 호출 한도를 넘었으면 요청서 입력값(conditions)만으로 매칭한다
        // (한도를 넘어도 오류로 막지 않고 GPT 없이 추천해서, 비용만 막고 화면은 계속 동작하게 한다)
        ParsedCriteria parsed = null;
        if (openAiMatchParser.isAvailable() && rateLimiter.tryAcquire(guestId)) {
            try {
                parsed = openAiMatchParser.parse(request.query());
            } catch (CustomException e) {
                log.warn("AI 픽 문장 분석 실패, 요청서 입력값으로 대체: {}", e.getMessage());
            }
        }
        ParsedCriteria criteria = AiPickCriteria.merge(parsed, request.category(), request.conditions());

        List<MatchResultItem> results = matchService.searchWith(guest, request.query(), criteria).results().stream()
                .limit(MAX_RESULTS)
                .toList();

        Map<Long, HostService> services = hostServiceRepository
                .findAllById(results.stream().map(MatchResultItem::serviceId).toList()).stream()
                .collect(Collectors.toMap(HostService::getServiceId, Function.identity()));

        return results.stream()
                .map(item -> toItem(item, services.get(item.serviceId())))
                .toList();
    }

    @Transactional
    public AiPickNotifyResponse notifyHosts(Long guestId, AiPickNotifyRequest request) {
        User guest = getUser(guestId);

        Map<Long, HostService> found = hostServiceRepository.findAllById(request.serviceIds()).stream()
                .collect(Collectors.toMap(HostService::getServiceId, Function.identity()));
        if (found.isEmpty()) {
            throw new CustomException(ErrorCode.SERVICE_NOT_FOUND);
        }

        // 한 호스트가 여러 서비스를 가지고 있어도 알림은 한 번만 보낸다 (요청한 순서대로 첫 서비스 기준)
        Map<Long, HostService> firstServiceByHost = new LinkedHashMap<>();
        for (Long serviceId : request.serviceIds()) {
            HostService hs = found.get(serviceId);
            if (hs == null || hs.getHost().getUserId().equals(guest.getUserId())) {
                continue; // 없는 서비스, 내 서비스에는 보내지 않음
            }
            firstServiceByHost.putIfAbsent(hs.getHost().getUserId(), hs);
        }

        int sent = 0;
        for (HostService hs : firstServiceByHost.values()) {
            String message = "'" + hs.getTitle() + "' 서비스에 AI 픽 요청이 도착했어요. 지금 확인하고 게스트와 매칭을 시작해보세요";
            if (notificationService.send(hs.getHost(), NotificationType.AI_PICK_REQUEST, message)) {
                sent++;
            }
        }
        return new AiPickNotifyResponse(sent);
    }

    private AiPickMatchItem toItem(MatchResultItem item, HostService hs) {
        int minPrice = hs == null ? 0 : hs.getOptions().stream()
                .map(ServiceOption::getPrice)
                .min(Integer::compare)
                .orElse(0);
        String unit = hs != null && hs.getCategory() != null ? hs.getCategory().getPriceBasis().getUnit() : "";
        long reviewCount = reviewRepository.countByHost_UserId(item.hostId());
        double score = Math.round(Math.min(1.0, Math.max(0.0, item.score() / BASE_MAX_SCORE)) * 100) / 100.0;

        return new AiPickMatchItem(item.serviceId(), item.category(), item.title(), item.region(),
                minPrice, unit, item.averageRating(), reviewCount, score,
                item.matchPercent(), item.matchedKeywords(), item.missedKeywords());
    }

    private User getUser(Long userId) {
        return userRepository.findById(userId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));
    }
}
