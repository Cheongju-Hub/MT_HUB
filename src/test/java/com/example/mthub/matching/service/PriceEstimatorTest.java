package com.example.mthub.matching.service;

import com.example.mthub.post.entity.PriceBasis;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;

class PriceEstimatorTest {

    private static final LocalDate D15 = LocalDate.of(2026, 10, 15);
    private static final LocalDate D16 = LocalDate.of(2026, 10, 16);
    private static final LocalDate D17 = LocalDate.of(2026, 10, 17);

    @Test
    void 펜션은_박수와_필요한_객실_수를_곱한다() {
        // 객실 20만원/1박, 10명 수용, 20명이 2박 -> 객실 2개 x 2박
        assertThat(PriceEstimator.estimateTotal(PriceBasis.PER_ROOM_PER_NIGHT, 200_000, 10, 20, D15, D17))
                .isEqualTo(800_000);
    }

    @Test
    void 전세버스는_일수와_필요한_차량_수를_곱한다() {
        // 1박 2일(시작일+1일)이면 2일, 45인승 버스에 100명이면 3대
        assertThat(PriceEstimator.estimateTotal(PriceBasis.PER_VEHICLE_PER_DAY, 500_000, 45, 100, D15, D16))
                .isEqualTo(3_000_000);
    }

    @Test
    void 음식점은_인원수를_곱한다() {
        assertThat(PriceEstimator.estimateTotal(PriceBasis.PER_PERSON, 15_000, 100, 20, D15, D16))
                .isEqualTo(300_000);
    }

    @Test
    void 장소_대관은_일수만_곱한다() {
        assertThat(PriceEstimator.estimateTotal(PriceBasis.PER_DAY, 300_000, 30, 50, D15, D16))
                .isEqualTo(600_000);
    }

    @Test
    void 날짜와_인원이_없으면_1박_1일_1명_기준이다() {
        assertThat(PriceEstimator.estimateTotal(PriceBasis.PER_ROOM_PER_NIGHT, 200_000, 10, null, null, null))
                .isEqualTo(200_000);
        assertThat(PriceEstimator.estimateTotal(PriceBasis.PER_PERSON, 15_000, 100, null, null, null))
                .isEqualTo(15_000);
        assertThat(PriceEstimator.estimateTotal(PriceBasis.PER_DAY, 300_000, 30, null, D15, D15))
                .isEqualTo(300_000);
    }

    @Test
    void 카테고리가_없으면_옵션_가격을_그대로_총액으로_본다() {
        assertThat(PriceEstimator.estimateTotal(null, 123_000, 10, 20, D15, D17)).isEqualTo(123_000);
    }

    @Test
    void 금액이_int_범위를_넘으면_상한으로_자른다() {
        assertThat(PriceEstimator.estimateTotal(PriceBasis.PER_PERSON, 2_000_000_000, 10, 10, null, null))
                .isEqualTo(Integer.MAX_VALUE);
    }
}
