package com.example.mthub.service.dto;

import com.example.mthub.service.entity.OptionImage;
import com.example.mthub.service.entity.ServiceImage;

/** 사진 한 장 — sortOrder 가 작을수록 앞이고 0번이 대표 사진 */
public record ImageResponse(Long imageId, String url, int sortOrder) {

    public static ImageResponse of(ServiceImage image) {
        return new ImageResponse(image.getImageId(), image.getUrl(), image.getSortOrder());
    }

    public static ImageResponse of(OptionImage image) {
        return new ImageResponse(image.getImageId(), image.getUrl(), image.getSortOrder());
    }
}
