package com.example.mthub.matching.dto;

// 프론트 AI 픽 카드 한 장 — "청평 힐사이드펜션 / 경기 가평 · 1박 20만원~ · ★4.8(32)"
public record AiPickMatchItem(
        Long serviceId,
        String category,
        String title,
        String region,
        int minPrice,        // 서비스 옵션 중 최저가 (원), 옵션이 없으면 0 -> 프론트가 "가격 문의"로 표시
        String priceUnit,    // 가격 단위 ("1박", "1대", "1인", "1일") - 카테고리 미분류면 빈 문자열
        Double averageRating,
        long reviewCount,
        double score         // 0~1 로 정규화한 추천 점수
) {
}
