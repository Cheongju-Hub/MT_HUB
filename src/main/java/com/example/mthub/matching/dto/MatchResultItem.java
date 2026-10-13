package com.example.mthub.matching.dto;

import com.example.mthub.service.entity.HostService;
import com.example.mthub.service.entity.ServiceOption;

public record MatchResultItem(
        Long serviceId,
        Long optionId,
        String title,
        String region,
        String category,
        Long hostId,
        String hostName,
        Integer price,              // 옵션 자체 가격 (카테고리별 기준 단위의 가격)
        String priceBasis,          // price 가 무엇의 가격인지 (PER_ROOM_PER_NIGHT 등), 카테고리 미분류면 null
        Integer estimatedTotal,     // 이번 요청 조건(인원/날짜)으로 환산한 예상 총액
        Integer estimatedPerPerson, // 예상 총액 / 인원 (인원 조건이 없으면 null)
        Integer capacity,
        String imageUrl,
        Double averageRating,
        int score
) {
    public static MatchResultItem of(HostService hs, ServiceOption best, Double avgRating, int score,
                                     Integer estimatedTotal, Integer headcount) {
        Integer perPerson = estimatedTotal != null && headcount != null && headcount > 0
                ? estimatedTotal / headcount : null;
        return new MatchResultItem(
                hs.getServiceId(),
                best != null ? best.getOptionId() : null,
                hs.getTitle(),
                hs.getRegion(),
                hs.getCategory() != null ? hs.getCategory().name() : null,
                hs.getHost().getUserId(),
                hs.getHost().getName(),
                best != null ? best.getPrice() : null,
                hs.getCategory() != null ? hs.getCategory().getPriceBasis().name() : null,
                estimatedTotal,
                perPerson,
                best != null ? best.getCapacity() : null,
                hs.getImageUrl(),
                avgRating,
                score
        );
    }
}
