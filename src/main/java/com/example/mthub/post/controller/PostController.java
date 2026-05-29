package com.example.mthub.post.controller;

import com.example.mthub.common.ApiResponse;
import com.example.mthub.post.dto.PostCreateRequest;
import com.example.mthub.post.dto.PostResponse;
import com.example.mthub.post.dto.PostUpdateRequest;
import com.example.mthub.post.service.PostService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/posts")
@RequiredArgsConstructor
public class PostController {

    private final PostService postService;

    @PostMapping
    public ResponseEntity<ApiResponse<PostResponse>> createPost(
            @AuthenticationPrincipal Long userId,
            @Valid @RequestBody PostCreateRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(postService.createPost(userId, request)));
    }

    @GetMapping
    public ResponseEntity<ApiResponse<List<PostResponse>>> getPosts() {
        return ResponseEntity.ok(ApiResponse.ok(postService.getPosts()));
    }

    @GetMapping("/{postId}")
    public ResponseEntity<ApiResponse<PostResponse>> getPost(
            @PathVariable Long postId) {
        return ResponseEntity.ok(ApiResponse.ok(postService.getPost(postId)));
    }

    @PatchMapping("/{postId}")
    public ResponseEntity<ApiResponse<PostResponse>> updatePost(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long postId,
            @Valid @RequestBody PostUpdateRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(postService.updatePost(userId, postId, request)));
    }

    @PatchMapping("/{postId}/close")
    public ResponseEntity<ApiResponse<PostResponse>> closePost(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long postId) {
        return ResponseEntity.ok(ApiResponse.ok(postService.closePost(userId, postId)));
    }

    @GetMapping("/me")
    public ResponseEntity<ApiResponse<List<PostResponse>>> getMyPosts(
            @AuthenticationPrincipal Long userId) {
        return ResponseEntity.ok(ApiResponse.ok(postService.getMyPosts(userId)));
    }
}
