package com.example.mthub.review.entity;

import org.springframework.data.domain.Sort;

/** 호스트 리뷰 목록 정렬 방식 — 같은 별점이면 최신순으로 이어서 정렬한다 */
public enum ReviewSort {
    LATEST,      // 최신순 (기본)
    RATING_DESC, // 별점 높은 순
    RATING_ASC;  // 별점 낮은 순

    public Sort toSort() {
        Sort latest = Sort.by(Sort.Direction.DESC, "createdAt").and(Sort.by(Sort.Direction.DESC, "reviewId"));
        return switch (this) {
            case LATEST -> latest;
            case RATING_DESC -> Sort.by(Sort.Direction.DESC, "rating").and(latest);
            case RATING_ASC -> Sort.by(Sort.Direction.ASC, "rating").and(latest);
        };
    }
}
