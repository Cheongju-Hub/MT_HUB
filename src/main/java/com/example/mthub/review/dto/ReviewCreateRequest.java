package com.example.mthub.review.dto;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import lombok.Getter;

@Getter
public class ReviewCreateRequest {

    // ✅ 호스트는 예약에서 파생되므로 클라이언트가 임의로 지정 불가 (신뢰 경계)
    @NotNull
    private Long reservationId;

    @NotNull
    @Min(1) @Max(5)
    private Integer rating;

    private String content;
}
