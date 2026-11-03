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
    private final Long serviceId;      // 리뷰가 달린 서비스 (견적 수락으로 생긴 예약의 리뷰는 서비스가 없어 null)
    private final String serviceTitle; // 위 서비스의 이름 (없으면 null)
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
        var option = review.getReservation().getServiceOption();
        this.serviceId = option != null ? option.getHostService().getServiceId() : null;
        this.serviceTitle = option != null ? option.getHostService().getTitle() : null;
        this.rating = review.getRating();
        this.content = review.getContent();
        this.createdAt = review.getCreatedAt();
    }
}
