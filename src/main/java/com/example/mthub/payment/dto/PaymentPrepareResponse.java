package com.example.mthub.payment.dto;

// pgProvider 가 null 이면 PG 결제창 없이 바로 confirm 을 호출하는 테스트 단계
public record PaymentPrepareResponse(
        String paymentId,
        int amount,
        String orderName,
        String pgProvider,
        String clientKey
) {
}
