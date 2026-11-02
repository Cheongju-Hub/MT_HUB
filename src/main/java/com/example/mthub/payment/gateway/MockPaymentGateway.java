package com.example.mthub.payment.gateway;

import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

import java.time.LocalDateTime;

/** PG 없이 서버가 바로 승인한 것으로 처리한다 — 로컬/테스트용 기본 구현 (환불도 상태만 기록) */
@Component
@ConditionalOnProperty(name = "payment.provider", havingValue = "mock", matchIfMissing = true)
public class MockPaymentGateway implements PaymentGateway {

    @Override
    public String provider() {
        return null;
    }

    @Override
    public String clientKey() {
        return null;
    }

    @Override
    public String customerKey(Long userId) {
        return null;
    }

    @Override
    public PgApproval approve(String paymentKey, String orderId, int amount) {
        return new PgApproval(paymentKey, amount, null, null, null, LocalDateTime.now());
    }

    @Override
    public void cancel(String paymentKey, int cancelAmount, String reason, String idempotencyKey) {
        // 외부 PG 가 없으므로 할 일이 없다
    }
}
