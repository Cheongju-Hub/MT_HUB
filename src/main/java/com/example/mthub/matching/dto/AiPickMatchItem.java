package com.example.mthub.matching.dto;

import java.util.List;

// 프론트 AI 픽 카드 한 장 — "청평 힐사이드펜션 / 경기 가평 · 1박 20만원~ · ★4.8(32)" + "조건 80% 일치 · 펜션 · 가평 · 바비큐"
public record AiPickMatchItem(
        Long serviceId,
        String category,
        String title,
        String region,
        int minPrice,        // 서비스 옵션 중 최저가 (원), 옵션이 없으면 0 -> 프론트가 "가격 문의"로 표시
        String priceUnit,    // 가격 단위 ("1박", "1대", "1인", "1일") - 카테고리 미분류면 빈 문자열
        Double averageRating,
        long reviewCount,
        double score,        // 0~1 로 정규화한 추천 점수
        Integer matchPercent,         // 사용자가 말한 조건 중 이 서비스가 만족하는 비율(0~100), 말한 조건이 없으면 null
        List<String> matchedKeywords, // 만족하는 조건
        List<String> missedKeywords   // 만족하지 못하는 조건
) {
}
