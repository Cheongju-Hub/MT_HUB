package com.example.mthub.review.dto;

import com.example.mthub.review.entity.Review;
import lombok.Getter;

import java.time.LocalDateTime;

@Getter
public class ReviewResponse {

    private final Long reviewId;
    private final Long guestId;
    private final String guestName;
    private final Long hostId;
    private final Long reservationId;
    private final Long postId;
    private final Integer rating;
    private final String content;
    private final LocalDateTime createdAt;

    public ReviewResponse(Review review) {
        this.reviewId = review.getReviewId();
        this.guestId = review.getGuest().getUserId();
        this.guestName = review.getGuest().getName();
        this.hostId = review.getHost().getUserId();
        this.reservationId = review.getReservation() != null ? review.getReservation().getReservationId() : null;
        this.postId = review.getPost() != null ? review.getPost().getPostId() : null;
        this.rating = review.getRating();
        this.content = review.getContent();
        this.createdAt = review.getCreatedAt();
    }
}
