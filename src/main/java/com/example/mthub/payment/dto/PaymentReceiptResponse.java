package com.example.mthub.payment.dto;

import com.example.mthub.payment.entity.Payment;

import java.time.LocalDateTime;

public record PaymentReceiptResponse(
        String paymentId,
        Long reservationId,
        String method,
        String methodDetail,
        int amount,
        LocalDateTime approvedAt,
        String receiptUrl
) {
    public static PaymentReceiptResponse of(Payment payment) {
        return new PaymentReceiptResponse(
                payment.getOrderId(),
                payment.getReservation().getReservationId(),
                payment.getMethod().name(),
                payment.getMethodDetail(),
                payment.getAmount(),
                payment.getApprovedAt(),
                payment.getReceiptUrl() // PG 가 주는 영수증 주소 (PG 없이 승인했으면 null)
        );
    }
}
