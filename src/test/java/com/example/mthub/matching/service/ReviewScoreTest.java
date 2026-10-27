package com.example.mthub.matching.service;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class ReviewScoreTest {

    @Test
    void 리뷰가_없으면_기준_평점이다() {
        assertThat(ReviewScore.of(null, 0)).isEqualTo(ReviewScore.PRIOR_MEAN);
        assertThat(ReviewScore.of(4.8, 0)).isEqualTo(ReviewScore.PRIOR_MEAN);
    }

    @Test
    void 리뷰가_많을수록_실제_평균에_가까워진다() {
        double few = ReviewScore.of(5.0, 1);
        double many = ReviewScore.of(5.0, 100);

        assertThat(few).isLessThan(many);
        assertThat(many).isGreaterThan(4.9).isLessThan(5.0);
    }

    @Test
    void 리뷰_1개짜리_만점보다_리뷰_많은_높은_평점이_앞선다() {
        double oneReview = ReviewScore.of(5.0, 1);
        double manyReviews = ReviewScore.of(4.7, 50);

        assertThat(manyReviews).isGreaterThan(oneReview);
    }

    @Test
    void 리뷰가_없는_서비스는_낮은_평점보다_위_높은_평점보다_아래다() {
        double none = ReviewScore.of(null, 0);

        assertThat(ReviewScore.of(2.0, 10)).isLessThan(none);
        assertThat(ReviewScore.of(4.8, 10)).isGreaterThan(none);
    }
}
