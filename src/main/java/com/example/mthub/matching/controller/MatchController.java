package com.example.mthub.matching.controller;

import com.example.mthub.common.ApiResponse;
import com.example.mthub.matching.dto.MatchSearchRequest;
import com.example.mthub.matching.dto.MatchSearchResponse;
import com.example.mthub.matching.dto.NotifyHostsRequest;
import com.example.mthub.matching.dto.NotifyHostsResponse;
import com.example.mthub.matching.service.MatchService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/matching")
@RequiredArgsConstructor
public class MatchController {

    private final MatchService matchService;

    // ✅ 자유 텍스트 조건 → GPT 파싱 → 등록된 서비스와 매칭해 랭킹 반환
    @PostMapping("/search")
    public ResponseEntity<ApiResponse<MatchSearchResponse>> search(
            @AuthenticationPrincipal Long userId,
            @Valid @RequestBody MatchSearchRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(matchService.search(userId, request.query())));
    }

    // ✅ 게스트가 결과에서 고른 서비스들의 호스트에게 알림 전송
    @PostMapping("/{matchRequestId}/notify")
    public ResponseEntity<ApiResponse<NotifyHostsResponse>> notifyHosts(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long matchRequestId,
            @Valid @RequestBody NotifyHostsRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(matchService.notifyHosts(userId, matchRequestId, request.serviceIds())));
    }
}
