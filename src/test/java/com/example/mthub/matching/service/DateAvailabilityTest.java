package com.example.mthub.matching.service;

import com.example.mthub.post.entity.PriceBasis;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;

import static org.assertj.core.api.Assertions.assertThat;

class DateAvailabilityTest {

    private static LocalDate d(int day) {
        return LocalDate.of(2026, 10, day);
    }

    @Test
    void 숙박은_퇴실일을_점유하지_않아_같은_날_입실이_가능하다() {
        // 기존 예약 15~17일(15, 16일 밤 점유), 새 요청 17~18일
        assertThat(DateAvailability.overlaps(PriceBasis.PER_ROOM_PER_NIGHT, d(17), d(18), d(15), d(17))).isFalse();
        // 반대로 새 요청이 15~17일이고 기존 예약이 17~18일이어도 겹치지 않음
        assertThat(DateAvailability.overlaps(PriceBasis.PER_ROOM_PER_NIGHT, d(15), d(17), d(17), d(18))).isFalse();
    }

    @Test
    void 숙박은_밤이_하루라도_겹치면_충돌한다() {
        assertThat(DateAvailability.overlaps(PriceBasis.PER_ROOM_PER_NIGHT, d(16), d(18), d(15), d(17))).isTrue();
        assertThat(DateAvailability.overlaps(PriceBasis.PER_ROOM_PER_NIGHT, d(15), d(20), d(16), d(17))).isTrue();
    }

    @Test
    void 일_단위_카테고리는_종료일까지_점유한다() {
        // 버스 15~17일 예약이 있으면 17일 요청은 충돌
        assertThat(DateAvailability.overlaps(PriceBasis.PER_VEHICLE_PER_DAY, d(17), d(18), d(15), d(17))).isTrue();
        assertThat(DateAvailability.overlaps(PriceBasis.PER_VEHICLE_PER_DAY, d(18), d(19), d(15), d(17))).isFalse();
        assertThat(DateAvailability.overlaps(PriceBasis.PER_DAY, d(15), null, d(15), null)).isTrue();
    }

    @Test
    void 종료일이_없으면_시작일_하루만_점유한다() {
        assertThat(DateAvailability.overlaps(PriceBasis.PER_ROOM_PER_NIGHT, d(15), null, d(15), null)).isTrue();
        assertThat(DateAvailability.overlaps(PriceBasis.PER_ROOM_PER_NIGHT, d(16), null, d(15), null)).isFalse();
    }

    @Test
    void 카테고리가_없으면_일_단위로_본다() {
        assertThat(DateAvailability.overlaps(null, d(17), d(18), d(15), d(17))).isTrue();
    }
}
