package com.example.mthub.matching.service;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class AiPickRateLimiterTest {

    @Test
    void 분당_한도까지만_허용하고_넘으면_거부한다() {
        AiPickRateLimiter limiter = new AiPickRateLimiter(3);
        long t = 1_000_000L;

        assertThat(limiter.tryAcquire(1L, t)).isTrue();
        assertThat(limiter.tryAcquire(1L, t + 1)).isTrue();
        assertThat(limiter.tryAcquire(1L, t + 2)).isTrue();
        assertThat(limiter.tryAcquire(1L, t + 3)).isFalse();
    }

    @Test
    void 사용자마다_따로_센다() {
        AiPickRateLimiter limiter = new AiPickRateLimiter(1);

        assertThat(limiter.tryAcquire(1L, 1_000L)).isTrue();
        assertThat(limiter.tryAcquire(1L, 1_001L)).isFalse();
        assertThat(limiter.tryAcquire(2L, 1_002L)).isTrue();
    }

    @Test
    void 한도_창_1분이_지난_호출은_세지_않는다() {
        AiPickRateLimiter limiter = new AiPickRateLimiter(1);

        assertThat(limiter.tryAcquire(1L, 0L)).isTrue();
        assertThat(limiter.tryAcquire(1L, 59_999L)).isFalse();
        assertThat(limiter.tryAcquire(1L, 60_001L)).isTrue(); // 1분 창이 지나 다시 허용
    }

    @Test
    void 거부된_호출은_한도에_기록되지_않는다() {
        AiPickRateLimiter limiter = new AiPickRateLimiter(1);

        assertThat(limiter.tryAcquire(1L, 0L)).isTrue();
        for (int i = 1; i <= 5; i++) {
            assertThat(limiter.tryAcquire(1L, 10_000L * i)).isFalse();
        }
        // 첫 호출이 창에서 빠지는 순간 바로 허용 (거부된 시도가 창을 밀어내지 않음)
        assertThat(limiter.tryAcquire(1L, 60_001L)).isTrue();
    }
}
