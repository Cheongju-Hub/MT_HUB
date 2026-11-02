package com.example.mthub.matching.service;

import com.example.mthub.post.entity.PriceBasis;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;

class DateAvailabilityOccupiedTest {

    private final LocalDate start = LocalDate.of(2026, 12, 20);

    @Test
    void 숙박은_퇴실일_전날까지_점유한다() {
        assertThat(DateAvailability.lastOccupiedDay(PriceBasis.PER_ROOM_PER_NIGHT, start, start.plusDays(2)))
                .isEqualTo(start.plusDays(1));
    }

    @Test
    void 숙박에서_종료일이_없으면_하루밤만_점유한다() {
        assertThat(DateAvailability.lastOccupiedDay(PriceBasis.PER_ROOM_PER_NIGHT, start, null)).isEqualTo(start);
        assertThat(DateAvailability.lastOccupiedDay(PriceBasis.PER_ROOM_PER_NIGHT, start, start)).isEqualTo(start);
    }

    @Test
    void 숙박이_아니면_종료일까지_점유한다() {
        assertThat(DateAvailability.lastOccupiedDay(PriceBasis.PER_DAY, start, start.plusDays(2))).isEqualTo(start.plusDays(2));
        assertThat(DateAvailability.lastOccupiedDay(PriceBasis.PER_VEHICLE_PER_DAY, start, null)).isEqualTo(start);
        assertThat(DateAvailability.lastOccupiedDay(null, start, start.plusDays(1))).isEqualTo(start.plusDays(1));
    }
}
