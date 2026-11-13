package com.example.mthub.reservation.entity;

import com.example.mthub.quote.entity.Quote;
import com.example.mthub.service.entity.ServiceOption;
import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

// 결제 금액 — 바로 예약은 예약할 때 정한 총액, 그 값이 없는 예전 예약은 옵션 가격 1회분, 견적 수락 예약은 견적 금액 (통합테스트 I-02)
class ReservationPriceTest {

    private final ServiceOption option = ServiceOption.builder().price(680_000).capacity(40).build();

    @Test
    void 바로_예약은_예약할_때_정한_총액() {
        Reservation reservation = Reservation.builder().serviceOption(option).totalPrice(1_360_000).build();
        assertThat(reservation.getPrice()).isEqualTo(1_360_000);
    }

    @Test
    void 총액이_없던_예전_예약은_옵션_가격_그대로() {
        Reservation reservation = Reservation.builder().serviceOption(option).build();
        assertThat(reservation.getPrice()).isEqualTo(680_000);
    }

    @Test
    void 견적_수락_예약은_견적_금액() {
        Quote quote = Quote.builder().price(950_000).build();
        Reservation reservation = Reservation.builder().quote(quote).build();
        assertThat(reservation.getPrice()).isEqualTo(950_000);
    }
}
