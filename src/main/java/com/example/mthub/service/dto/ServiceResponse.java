package com.example.mthub.service.dto;

import com.example.mthub.post.entity.PostCategory;
import com.example.mthub.service.entity.HostService;
import lombok.Getter;

import java.util.List;

@Getter
public class ServiceResponse {

    private final Long serviceId;
    private final Long hostId;
    private final String hostName;
    private final String title;
    private final String description;
    private final String region;
    private final PostCategory category;
    private final String imageUrl;          // 대표 사진 (images 의 첫 번째)
    private final List<ImageResponse> images; // 서비스 사진 전체 (순서대로)
    private final List<ServiceOptionResponse> options;
    private final Double averageRating;

    public ServiceResponse(HostService service, Double averageRating) {
        this.serviceId = service.getServiceId();
        this.hostId = service.getHost().getUserId();
        this.hostName = service.getHost().getName();
        this.title = service.getTitle();
        this.description = service.getDescription();
        this.region = service.getRegion();
        this.category = service.getCategory();
        this.imageUrl = service.getImageUrl();
        this.images = service.getImages().stream().map(ImageResponse::of).toList();
        this.options = service.getOptions().stream()
                .map(ServiceOptionResponse::new)
                .toList();
        this.averageRating = averageRating != null
                ? Math.round(averageRating * 10.0) / 10.0  // 소수점 1자리
                : null;
    }
}
