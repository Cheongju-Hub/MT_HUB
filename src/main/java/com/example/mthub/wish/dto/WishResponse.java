package com.example.mthub.wish.dto;

import com.example.mthub.wish.entity.Wish;
import lombok.Getter;

@Getter
public class WishResponse {

    private final Long wishId;
    private final Long serviceId;
    private final String serviceTitle;
    private final Long postId;
    private final String postTitle;

    public WishResponse(Wish wish) {
        this.wishId = wish.getWishId();
        this.serviceId = wish.getService() != null ? wish.getService().getServiceId() : null;
        this.serviceTitle = wish.getService() != null ? wish.getService().getTitle() : null;
        this.postId = wish.getPost() != null ? wish.getPost().getPostId() : null;
        this.postTitle = wish.getPost() != null ? wish.getPost().getTitle() : null;
    }
}
