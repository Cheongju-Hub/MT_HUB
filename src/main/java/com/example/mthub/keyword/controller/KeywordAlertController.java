package com.example.mthub.keyword.controller;

import com.example.mthub.common.ApiResponse;
import com.example.mthub.keyword.dto.KeywordAlertRequest;
import com.example.mthub.keyword.dto.KeywordAlertResponse;
import com.example.mthub.keyword.service.KeywordAlertService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/** 새 견적 요청글 키워드 알림 — 내가 등록한 키워드가 들어 있는 새 요청글이 올라오면 알림을 받는다 */
@RestController
@RequestMapping("/api/keyword-alerts")
@RequiredArgsConstructor
public class KeywordAlertController {

    private final KeywordAlertService keywordAlertService;

    @GetMapping
    public ResponseEntity<ApiResponse<List<KeywordAlertResponse>>> getMyKeywords(@AuthenticationPrincipal Long userId) {
        return ResponseEntity.ok(ApiResponse.ok(keywordAlertService.getMyKeywords(userId)));
    }

    @PostMapping
    public ResponseEntity<ApiResponse<KeywordAlertResponse>> addKeyword(
            @AuthenticationPrincipal Long userId,
            @Valid @RequestBody KeywordAlertRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(keywordAlertService.addKeyword(userId, request.getKeyword())));
    }

    @DeleteMapping("/{alertId}")
    public ResponseEntity<ApiResponse<Void>> deleteKeyword(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long alertId) {
        keywordAlertService.deleteKeyword(userId, alertId);
        return ResponseEntity.ok(ApiResponse.ok(null));
    }
}
