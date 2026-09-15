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
    private final String hostName;
    private final Long reservationId;
    private final Integer rating;
    private final String content;
    private final LocalDateTime createdAt;

    public ReviewResponse(Review review) {
        this.reviewId = review.getReviewId();
        this.guestId = review.getGuest().getUserId();
        this.guestName = review.getGuest().getName();
        this.hostId = review.getHost().getUserId();
        this.hostName = review.getHost().getName();
        this.reservationId = review.getReservation().getReservationId();
        this.rating = review.getRating();
        this.content = review.getContent();
        this.createdAt = review.getCreatedAt();
    }
}
