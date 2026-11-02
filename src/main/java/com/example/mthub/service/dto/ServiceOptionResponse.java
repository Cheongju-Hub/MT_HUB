package com.example.mthub.service.dto;

import com.example.mthub.service.entity.ServiceOption;
import lombok.Getter;

import java.util.List;

@Getter
public class ServiceOptionResponse {

    private final Long optionId;
    private final String name;
    private final String description;
    private final Integer price;
    private final Integer capacity;
    private final String imageUrl;          // 대표 사진 (images 의 첫 번째)
    private final List<ImageResponse> images; // 옵션 사진 전체 (순서대로)

    public ServiceOptionResponse(ServiceOption option) {
        this.optionId = option.getOptionId();
        this.name = option.getName();
        this.description = option.getDescription();
        this.price = option.getPrice();
        this.capacity = option.getCapacity();
        this.imageUrl = option.getImageUrl();
        this.images = option.getImages().stream().map(ImageResponse::of).toList();
    }
}
