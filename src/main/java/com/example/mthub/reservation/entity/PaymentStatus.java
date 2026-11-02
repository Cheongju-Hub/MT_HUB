package com.example.mthub.reservation.entity;

public enum PaymentStatus {
    PENDING,           // 결제 전
    PAID,              // 결제 완료 (취소했지만 환불 금액이 0원이면 이 상태로 남는다)
    FAILED,
    REFUNDED,          // 전액 환불
    PARTIAL_REFUNDED   // 일부 환불 (취소 수수료를 뺀 금액만 환불)
}
