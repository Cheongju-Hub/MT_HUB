package com.example.mthub.matching.service;

import com.example.mthub.post.entity.PriceBasis;

import java.time.LocalDate;

// ✅ 날짜 구간 겹침 판정 — PriceEstimator 와 같은 규칙으로 "점유하는 기간"을 정한다
// 숙박(객실/1박)은 퇴실일을 점유하지 않음: 10/15~10/17 예약은 15, 16일 밤만 점유 -> 10/17 입실은 가능
// 그 외(차량/대관/식당)는 일 단위라 종료일까지 점유
public final class DateAvailability {

    private DateAvailability() {
    }

    // 종료일이 없거나 시작일 이전이면 시작일 하루(1박)만 점유하는 것으로 본다. basis 가 null 이면 일 단위
    public static boolean overlaps(PriceBasis basis,
                                   LocalDate startA, LocalDate endA,
                                   LocalDate startB, LocalDate endB) {
        LocalDate toA = exclusiveEnd(basis, startA, endA);
        LocalDate toB = exclusiveEnd(basis, startB, endB);
        return startA.isBefore(toB) && startB.isBefore(toA);
    }

    // 실제로 점유하는 마지막 날(포함) — 화면에 "예약된 날짜"로 보여줄 때 쓴다 (숙박은 퇴실일 전날까지)
    public static LocalDate lastOccupiedDay(PriceBasis basis, LocalDate start, LocalDate end) {
        return exclusiveEnd(basis, start, end).minusDays(1);
    }

    private static LocalDate exclusiveEnd(PriceBasis basis, LocalDate start, LocalDate end) {
        boolean hasEnd = end != null && end.isAfter(start);
        if (basis == PriceBasis.PER_ROOM_PER_NIGHT) {
            return hasEnd ? end : start.plusDays(1);
        }
        return (hasEnd ? end : start).plusDays(1);
    }
}
