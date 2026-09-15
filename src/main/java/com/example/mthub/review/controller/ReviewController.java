package com.example.mthub.review.controller;

import com.example.mthub.common.ApiResponse;
import com.example.mthub.review.dto.ReviewCreateRequest;
import com.example.mthub.review.dto.ReviewResponse;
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
    public ResponseEntity<ApiResponse<List<ReviewResponse>>> getReviewsByHost(@PathVariable Long hostId) {
        return ResponseEntity.ok(ApiResponse.ok(reviewService.getReviewsByHost(hostId)));
    }

    @GetMapping("/me")
    public ResponseEntity<ApiResponse<List<ReviewResponse>>> getMyReviews(
            @AuthenticationPrincipal Long userId) {
        return ResponseEntity.ok(ApiResponse.ok(reviewService.getMyReviews(userId)));
    }
}
