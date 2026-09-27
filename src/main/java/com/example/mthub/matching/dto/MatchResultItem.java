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
        Integer price,
        Integer capacity,
        String imageUrl,
        Double averageRating,
        int score
) {
    public static MatchResultItem of(HostService hs, ServiceOption best, Double avgRating, int score) {
        return new MatchResultItem(
                hs.getServiceId(),
                best != null ? best.getOptionId() : null,
                hs.getTitle(),
                hs.getRegion(),
                hs.getCategory() != null ? hs.getCategory().name() : null,
                hs.getHost().getUserId(),
                hs.getHost().getName(),
                best != null ? best.getPrice() : null,
                best != null ? best.getCapacity() : null,
                hs.getImageUrl(),
                avgRating,
                score
        );
    }
}
