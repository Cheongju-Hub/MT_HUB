package com.example.mthub.reservation.service;

import lombok.Getter;
import lombok.Setter;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;

import java.time.LocalDate;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;

/**
 * 예약 취소 시 환불 규정.
 *
 * - 게스트가 취소: 이용 시작일까지 남은 일수에 따라 단계별 환불율을 적용한다 (application.yaml 의 refund.tiers 로 조정)
 * - 호스트가 취소: 사유와 시점에 상관없이 전액 환불
 * - 이용 시작일이 지난 예약은 취소할 수 없다 (서비스에서 막음)
 * - 이용 날짜가 정해지지 않은 예약은 남은 일수를 알 수 없으므로 전액 환불
 */
@Component
@ConfigurationProperties(prefix = "refund")
@Getter
@Setter
public class RefundPolicy {

    // "이용 시작일까지 minDaysBefore 일 이상 남았으면 percent % 환불" — 가장 큰 minDaysBefore 부터 맞는 단계를 적용한다
    private List<Tier> tiers = new ArrayList<>(List.of(
            new Tier(7, 100), new Tier(3, 70), new Tier(1, 50), new Tier(0, 0)));

    @Getter
    @Setter
    public static class Tier {
        private int minDaysBefore;
        private int percent;

        public Tier() {
        }

        public Tier(int minDaysBefore, int percent) {
            this.minDaysBefore = minDaysBefore;
            this.percent = percent;
        }
    }

    /** 환불 계산 결과 — daysBefore 는 이용 날짜가 없으면 null */
    public record Quote(int paidAmount, int refundPercent, int refundAmount, Long daysBefore, boolean byHost) {
    }

    public Quote quote(int paidAmount, LocalDate startDate, LocalDate today, boolean cancelledByHost) {
        Long daysBefore = startDate == null ? null : ChronoUnit.DAYS.between(today, startDate);
        int percent = cancelledByHost || daysBefore == null ? 100 : percentFor(daysBefore);
        // 환불율을 곱한 뒤 원 단위 미만은 버린다 (정수 계산이라 소수점이 생기지 않는다)
        int refund = (int) ((long) paidAmount * percent / 100);
        return new Quote(paidAmount, percent, refund, daysBefore, cancelledByHost);
    }

    int percentFor(long daysBefore) {
        return tiers.stream()
                .sorted(Comparator.comparingInt(Tier::getMinDaysBefore).reversed())
                .filter(t -> daysBefore >= t.getMinDaysBefore())
                .map(Tier::getPercent)
                .findFirst()
                .orElse(0);
    }
}
