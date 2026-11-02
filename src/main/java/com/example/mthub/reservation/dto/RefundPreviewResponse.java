package com.example.mthub.reservation.dto;

import lombok.Getter;

/**
 * 취소하기 전에 화면에 보여줄 환불 미리보기 — 지금 취소하면 얼마가 환불되는지 알려준다.
 * 취소할 수 없는 예약이면 cancellable 이 false 이고 reason 에 이유가 담긴다.
 */
@Getter
public class RefundPreviewResponse {

    private final Long reservationId;
    private final boolean cancellable;
    private final String reason;        // 취소할 수 없을 때만 (이미 취소됨, 이용 시작 후)
    private final boolean paid;         // 결제한 예약인지 (false 면 환불할 돈이 없다)
    private final Integer paidAmount;   // 결제한 금액 (결제 전이면 null)
    private final Integer refundPercent;
    private final Integer refundAmount;
    private final Long daysBeforeStart; // 이용 시작일까지 남은 일수 (이용 날짜가 없으면 null)
    private final boolean cancelledByHost; // 미리보기를 요청한 사람이 호스트라서 전액 환불 규정을 적용했는지

    private RefundPreviewResponse(Long reservationId, boolean cancellable, String reason, boolean paid,
                                  Integer paidAmount, Integer refundPercent, Integer refundAmount,
                                  Long daysBeforeStart, boolean cancelledByHost) {
        this.reservationId = reservationId;
        this.cancellable = cancellable;
        this.reason = reason;
        this.paid = paid;
        this.paidAmount = paidAmount;
        this.refundPercent = refundPercent;
        this.refundAmount = refundAmount;
        this.daysBeforeStart = daysBeforeStart;
        this.cancelledByHost = cancelledByHost;
    }

    public static RefundPreviewResponse notCancellable(Long reservationId, String reason) {
        return new RefundPreviewResponse(reservationId, false, reason, false, null, null, null, null, false);
    }

    public static RefundPreviewResponse unpaid(Long reservationId, Long daysBefore, boolean cancelledByHost) {
        return new RefundPreviewResponse(reservationId, true, null, false, null, null, 0, daysBefore, cancelledByHost);
    }

    public static RefundPreviewResponse paid(Long reservationId, int paidAmount, int refundPercent, int refundAmount,
                                             Long daysBefore, boolean cancelledByHost) {
        return new RefundPreviewResponse(reservationId, true, null, true, paidAmount, refundPercent, refundAmount,
                daysBefore, cancelledByHost);
    }
}
