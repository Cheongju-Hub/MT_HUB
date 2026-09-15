package com.example.mthub.postdraft.controller;

import com.example.mthub.common.ApiResponse;
import com.example.mthub.postdraft.dto.PostDraftRequest;
import com.example.mthub.postdraft.dto.PostDraftResponse;
import com.example.mthub.postdraft.service.PostDraftService;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/post-drafts")
@RequiredArgsConstructor
public class PostDraftController {

    private final PostDraftService postDraftService;

    @GetMapping("/me")
    public ResponseEntity<ApiResponse<PostDraftResponse>> getMyDraft(
            @AuthenticationPrincipal Long userId) {
        return ResponseEntity.ok(ApiResponse.ok(postDraftService.getDraft(userId)));
    }

    @PutMapping("/me")
    public ResponseEntity<ApiResponse<PostDraftResponse>> saveMyDraft(
            @AuthenticationPrincipal Long userId,
            @RequestBody PostDraftRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(postDraftService.saveDraft(userId, request)));
    }

    @DeleteMapping("/me")
    public ResponseEntity<ApiResponse<Void>> deleteMyDraft(
            @AuthenticationPrincipal Long userId) {
        postDraftService.deleteDraft(userId);
        return ResponseEntity.ok(ApiResponse.ok(null));
    }
}
