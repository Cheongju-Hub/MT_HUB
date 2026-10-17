package com.example.mthub.payment.entity;

public enum PayStatus {
    READY, // 결제 준비됨 (주문번호 발급, 승인 전)
    PAID   // 승인 완료
}
