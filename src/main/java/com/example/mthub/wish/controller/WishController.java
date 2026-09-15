package com.example.mthub.wish.controller;

import com.example.mthub.common.ApiResponse;
import com.example.mthub.wish.dto.WishResponse;
import com.example.mthub.wish.service.WishService;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/wishes")
@RequiredArgsConstructor
public class WishController {

    private final WishService wishService;

    @PostMapping("/{serviceId}")
    public ResponseEntity<ApiResponse<WishResponse>> addWish(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(wishService.addWish(userId, serviceId)));
    }

    @DeleteMapping("/{serviceId}")
    public ResponseEntity<ApiResponse<Void>> removeWish(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long serviceId) {
        wishService.removeWish(userId, serviceId);
        return ResponseEntity.ok(ApiResponse.ok(null));
    }

    @GetMapping("/me")
    public ResponseEntity<ApiResponse<List<WishResponse>>> getMyWishes(
            @AuthenticationPrincipal Long userId) {
        return ResponseEntity.ok(ApiResponse.ok(wishService.getMyWishes(userId)));
    }

    @PostMapping("/posts/{postId}")
    public ResponseEntity<ApiResponse<WishResponse>> addPostWish(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long postId) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(wishService.addPostWish(userId, postId)));
    }

    @DeleteMapping("/posts/{postId}")
    public ResponseEntity<ApiResponse<Void>> removePostWish(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long postId) {
        wishService.removePostWish(userId, postId);
        return ResponseEntity.ok(ApiResponse.ok(null));
    }
}
