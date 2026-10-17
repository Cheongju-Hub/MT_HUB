package com.example.mthub.stats.dto;

// 카테고리 시세 — 등록된 서비스 옵션 가격 기준. 데이터가 없으면 min/avg/max 는 null, count 는 0
public record PriceStatsResponse(
        Integer min,
        Integer avg,
        Integer max,
        String unitLabel, // 가격 기준 설명 (예: "1박 · 객실 기준")
        long count        // 집계에 쓴 옵션 수
) {
}
