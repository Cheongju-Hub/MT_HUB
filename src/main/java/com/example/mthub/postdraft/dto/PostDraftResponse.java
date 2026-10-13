package com.example.mthub.postdraft.dto;

import com.example.mthub.post.entity.PostCategory;
import com.example.mthub.postdraft.entity.PostDraft;
import lombok.Getter;

import java.time.LocalDate;
import java.time.LocalDateTime;

@Getter
public class PostDraftResponse {

    private final Long draftId;
    private final String title;
    private final String content;
    private final String region;
    private final LocalDate startDate;
    private final LocalDate endDate;
    private final Integer headcount;
    private final Integer budget;
    private final PostCategory category;
    private final LocalDateTime updatedAt;

    public PostDraftResponse(PostDraft draft) {
        this.draftId = draft.getDraftId();
        this.title = draft.getTitle();
        this.content = draft.getContent();
        this.region = draft.getRegion();
        this.startDate = draft.getStartDate();
        this.endDate = draft.getEndDate();
        this.headcount = draft.getHeadcount();
        this.budget = draft.getBudget();
        this.category = draft.getCategory();
        this.updatedAt = draft.getUpdatedAt();
    }
}
