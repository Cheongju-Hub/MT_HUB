package com.example.mthub.matching.controller;

import com.example.mthub.common.ApiResponse;
import com.example.mthub.matching.dto.AiPickMatchItem;
import com.example.mthub.matching.dto.AiPickMatchRequest;
import com.example.mthub.matching.dto.AiPickNotifyRequest;
import com.example.mthub.matching.dto.AiPickNotifyResponse;
import com.example.mthub.matching.service.AiPickService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

// ✅ 프론트 AI 픽 화면 전용 API (docs/ai_pick_api.md)
@RestController
@RequestMapping("/api/ai-pick")
@RequiredArgsConstructor
public class AiPickController {

    private final AiPickService aiPickService;

    @PostMapping("/matches")
    public ResponseEntity<ApiResponse<List<AiPickMatchItem>>> matches(
            @AuthenticationPrincipal Long userId,
            @Valid @RequestBody AiPickMatchRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(aiPickService.matches(userId, request)));
    }

    @PostMapping("/notifications")
    public ResponseEntity<ApiResponse<AiPickNotifyResponse>> notifications(
            @AuthenticationPrincipal Long userId,
            @Valid @RequestBody AiPickNotifyRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(aiPickService.notifyHosts(userId, request)));
    }
}
