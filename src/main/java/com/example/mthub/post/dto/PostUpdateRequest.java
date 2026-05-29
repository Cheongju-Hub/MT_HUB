package com.example.mthub.post.dto;

import com.example.mthub.post.entity.PostCategory;
import jakarta.validation.constraints.*;
import lombok.Getter;

import java.time.LocalDate;

@Getter
public class PostUpdateRequest {

    @NotBlank(message = "제목은 필수입니다.")
    @Size(max = 200, message = "제목은 200자 이하이어야 합니다.")
    private String title;

    @NotBlank(message = "내용은 필수입니다.")
    private String content;

    @Size(max = 100)
    private String region;

    @FutureOrPresent(message = "시작 날짜는 오늘 이후여야 합니다.")
    private LocalDate startDate;

    private LocalDate endDate;

    @Min(value = 1, message = "인원수는 1명 이상이어야 합니다.")
    private Integer headcount;

    @Min(value = 0, message = "예산은 0 이상이어야 합니다.")
    private Integer budget;

    private PostCategory category;
}
