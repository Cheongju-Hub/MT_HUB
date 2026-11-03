package com.example.mthub.review.controller;

import com.example.mthub.common.ApiResponse;
import com.example.mthub.review.dto.ReviewCreateRequest;
import com.example.mthub.review.dto.ReviewResponse;
import com.example.mthub.review.entity.ReviewSort;
import com.example.mthub.review.service.ReviewService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/reviews")
@RequiredArgsConstructor
public class ReviewController {

    private final ReviewService reviewService;

    @PostMapping
    public ResponseEntity<ApiResponse<ReviewResponse>> createReview(
            @AuthenticationPrincipal Long userId,
            @Valid @RequestBody ReviewCreateRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(reviewService.createReview(userId, request)));
    }

    @GetMapping("/host/{hostId}")
    public ResponseEntity<ApiResponse<List<ReviewResponse>>> getReviewsByHost(
            @PathVariable Long hostId,
            // LATEST(최신순, 기본) / RATING_DESC(별점 높은 순) / RATING_ASC(별점 낮은 순)
            @RequestParam(defaultValue = "LATEST") ReviewSort sort) {
        return ResponseEntity.ok(ApiResponse.ok(reviewService.getReviewsByHost(hostId, sort)));
    }

    /** 한 서비스의 리뷰만 (정렬은 호스트 리뷰와 같은 ?sort=) */
    @GetMapping("/service/{serviceId}")
    public ResponseEntity<ApiResponse<List<ReviewResponse>>> getReviewsByService(
            @PathVariable Long serviceId,
            @RequestParam(defaultValue = "LATEST") ReviewSort sort) {
        return ResponseEntity.ok(ApiResponse.ok(reviewService.getReviewsByService(serviceId, sort)));
    }

    @GetMapping("/me")
    public ResponseEntity<ApiResponse<List<ReviewResponse>>> getMyReviews(
            @AuthenticationPrincipal Long userId) {
        return ResponseEntity.ok(ApiResponse.ok(reviewService.getMyReviews(userId)));
    }
}
