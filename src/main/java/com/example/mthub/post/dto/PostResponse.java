package com.example.mthub.post.dto;

import com.example.mthub.post.entity.Post;
import com.example.mthub.post.entity.PostCategory;
import com.example.mthub.post.entity.PostStatus;
import lombok.Getter;

import java.time.LocalDate;
import java.time.LocalDateTime;

@Getter
public class PostResponse {

    private final Long postId;
    private final Long userId;
    private final String userName;
    private final String title;
    private final String content;
    private final String region;
    private final LocalDate startDate;
    private final LocalDate endDate;
    private final Integer headcount;
    private final Integer budget;
    private final PostCategory category;
    private final PostStatus status;
    private final LocalDateTime createdAt;

    public PostResponse(Post post) {
        this.postId = post.getPostId();
        this.userId = post.getUser().getUserId();
        this.userName = post.getUser().getName();
        this.title = post.getTitle();
        this.content = post.getContent();
        this.region = post.getRegion();
        this.startDate = post.getStartDate();
        this.endDate = post.getEndDate();
        this.headcount = post.getHeadcount();
        this.budget = post.getBudget();
        this.category = post.getCategory();
        this.status = post.getStatus();
        this.createdAt = post.getCreatedAt();
    }
}
