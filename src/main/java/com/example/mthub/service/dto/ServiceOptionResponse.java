package com.example.mthub.service.dto;

import com.example.mthub.service.entity.ServiceOption;
import lombok.Getter;

@Getter
public class ServiceOptionResponse {

    private final Long optionId;
    private final String name;
    private final String description;
    private final Integer price;
    private final Integer capacity;
    private final String imageUrl;

    public ServiceOptionResponse(ServiceOption option) {
        this.optionId = option.getOptionId();
        this.name = option.getName();
        this.description = option.getDescription();
        this.price = option.getPrice();
        this.capacity = option.getCapacity();
        this.imageUrl = option.getImageUrl();
    }
}
