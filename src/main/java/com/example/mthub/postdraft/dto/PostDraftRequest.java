package com.example.mthub.postdraft.dto;

import com.example.mthub.post.entity.PostCategory;
import lombok.Getter;

import java.time.LocalDate;

@Getter
public class PostDraftRequest {
    private String title;
    private String content;
    private String region;
    private LocalDate startDate;
    private LocalDate endDate;
    private Integer headcount;
    private Integer budget;
    private PostCategory category;
}
