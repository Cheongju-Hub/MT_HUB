package com.example.mthub.postdraft.dto;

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
    private String category;
}
