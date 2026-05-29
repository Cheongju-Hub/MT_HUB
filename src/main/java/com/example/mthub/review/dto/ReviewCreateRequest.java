package com.example.mthub.review.dto;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import lombok.Getter;

@Getter
public class ReviewCreateRequest {

    @NotNull
    private Long hostId;

    private Long reservationId;

    private Long postId;

    @NotNull
    @Min(1) @Max(5)
    private Integer rating;

    private String content;
}
