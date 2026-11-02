package com.example.mthub.reservation.service;

import org.junit.jupiter.api.Test;

import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;

class RefundPolicyTest {

    private final RefundPolicy policy = new RefundPolicy();
    private final LocalDate today = LocalDate.of(2026, 11, 10);

    @Test
    void 이용_7일_전까지는_전액_환불이다() {
        assertThat(policy.quote(200_000, today.plusDays(7), today, false).refundAmount()).isEqualTo(200_000);
        assertThat(policy.quote(200_000, today.plusDays(30), today, false).refundPercent()).isEqualTo(100);
    }

    @Test
    void 남은_일수에_따라_환불율이_단계별로_내려간다() {
        assertThat(policy.quote(200_000, today.plusDays(6), today, false).refundPercent()).isEqualTo(70);
        assertThat(policy.quote(200_000, today.plusDays(3), today, false).refundAmount()).isEqualTo(140_000);
        assertThat(policy.quote(200_000, today.plusDays(2), today, false).refundPercent()).isEqualTo(50);
        assertThat(policy.quote(200_000, today.plusDays(1), today, false).refundAmount()).isEqualTo(100_000);
    }

    @Test
    void 이용_당일에는_환불이_없다() {
        RefundPolicy.Quote quote = policy.quote(200_000, today, today, false);

        assertThat(quote.refundPercent()).isZero();
        assertThat(quote.refundAmount()).isZero();
        assertThat(quote.daysBefore()).isZero();
    }

    @Test
    void 호스트가_취소하면_당일이어도_전액_환불이다() {
        RefundPolicy.Quote quote = policy.quote(200_000, today, today, true);

        assertThat(quote.refundPercent()).isEqualTo(100);
        assertThat(quote.refundAmount()).isEqualTo(200_000);
        assertThat(quote.byHost()).isTrue();
    }

    @Test
    void 이용_날짜가_없으면_전액_환불이다() {
        RefundPolicy.Quote quote = policy.quote(200_000, null, today, false);

        assertThat(quote.refundAmount()).isEqualTo(200_000);
        assertThat(quote.daysBefore()).isNull();
    }

    @Test
    void 환불_금액은_원_단위_미만을_버린다() {
        // 33,333원의 70% = 23,333.1 -> 23,333
        assertThat(policy.quote(33_333, today.plusDays(4), today, false).refundAmount()).isEqualTo(23_333);
    }

    @Test
    void 설정한_단계가_순서와_상관없이_적용된다() {
        RefundPolicy custom = new RefundPolicy();
        custom.setTiers(java.util.List.of(
                new RefundPolicy.Tier(0, 20), new RefundPolicy.Tier(10, 100), new RefundPolicy.Tier(5, 60)));

        assertThat(custom.percentFor(12)).isEqualTo(100);
        assertThat(custom.percentFor(7)).isEqualTo(60);
        assertThat(custom.percentFor(1)).isEqualTo(20);
    }

    @Test
    void 어느_단계에도_맞지_않으면_환불이_없다() {
        RefundPolicy custom = new RefundPolicy();
        custom.setTiers(java.util.List.of(new RefundPolicy.Tier(3, 100)));

        assertThat(custom.percentFor(1)).isZero();
    }
}
