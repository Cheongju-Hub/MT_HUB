package com.example.mthub.stats.controller;

import com.example.mthub.common.ApiResponse;
import com.example.mthub.post.entity.PostCategory;
import com.example.mthub.stats.dto.PriceStatsResponse;
import com.example.mthub.stats.service.StatsService;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/stats")
@RequiredArgsConstructor
public class StatsController {

    private final StatsService statsService;

    @GetMapping("/prices")
    public ResponseEntity<ApiResponse<PriceStatsResponse>> prices(@RequestParam PostCategory category) {
        return ResponseEntity.ok(ApiResponse.ok(statsService.priceStats(category)));
    }
}
