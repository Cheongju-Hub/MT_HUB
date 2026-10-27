package com.example.mthub.matching.service;

/**
 * 추천 순위에서 조건 점수가 같을 때 우선순위를 정하는 리뷰 점수.
 *
 * 평균 별점만 쓰면 리뷰가 1개인 5.0점 서비스가 리뷰 100개인 4.8점 서비스보다 위로 올라가므로,
 * 리뷰가 적을수록 기준 평점(PRIOR_MEAN)에 가깝게 보정한다 (리뷰 PRIOR_WEIGHT 개를 기준 평점으로 미리 가진 것으로 계산).
 * 리뷰가 없는 서비스는 기준 평점 그대로라서, 평점이 낮은 서비스보다는 위, 높은 서비스보다는 아래에 놓인다.
 */
final class ReviewScore {

    static final double PRIOR_MEAN = 3.5;
    static final int PRIOR_WEIGHT = 3;

    private ReviewScore() {
    }

    static double of(Double averageRating, long reviewCount) {
        if (averageRating == null || reviewCount <= 0) {
            return PRIOR_MEAN;
        }
        return (averageRating * reviewCount + PRIOR_MEAN * PRIOR_WEIGHT) / (reviewCount + PRIOR_WEIGHT);
    }
}
