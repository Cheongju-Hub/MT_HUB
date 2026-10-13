package com.example.mthub.matching.service;

import com.example.mthub.post.entity.PriceBasis;

import java.time.LocalDate;
import java.time.temporal.ChronoUnit;

// ✅ 옵션 가격 → 이번 요청의 예상 총액
// 날짜가 없거나 하루짜리면 1박/1일로 본다. "1박 2일"(시작일+1일)은 숙박 1박, 차량/대관 2일
public final class PriceEstimator {

    private PriceEstimator() {
    }

    // basis 가 null(카테고리 미분류)이면 옵션 가격을 그대로 총액으로 본다
    public static int estimateTotal(PriceBasis basis, int price, int capacity, Integer headcount,
                                    LocalDate startDate, LocalDate endDate) {
        if (basis == null) return price;

        long gap = startDate != null && endDate != null && endDate.isAfter(startDate)
                ? ChronoUnit.DAYS.between(startDate, endDate) : 0;
        long nights = Math.max(1, gap);
        long days = gap + 1;

        long total = switch (basis) {
            case PER_ROOM_PER_NIGHT -> (long) price * nights * unitsNeeded(capacity, headcount);
            case PER_VEHICLE_PER_DAY -> (long) price * days * unitsNeeded(capacity, headcount);
            case PER_PERSON -> (long) price * (headcount == null ? 1 : Math.max(1, headcount));
            case PER_DAY -> (long) price * days;
        };
        return (int) Math.min(total, Integer.MAX_VALUE);
    }

    // 인원을 다 수용하려면 필요한 객실/차량 수
    static long unitsNeeded(int capacity, Integer headcount) {
        if (headcount == null || headcount <= 0 || capacity <= 0) return 1;
        return Math.max(1, (headcount + capacity - 1) / capacity);
    }
}
