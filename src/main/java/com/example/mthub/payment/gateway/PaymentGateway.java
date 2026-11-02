package com.example.mthub.payment.gateway;

import com.example.mthub.payment.entity.PayMethod;

import java.time.LocalDateTime;

/**
 * 결제사(PG) 연동 창구. 구현체를 설정(payment.provider)으로 고른다.
 * - mock: PG 없이 서버가 바로 승인한 것으로 처리 (기본값, 테스트/로컬)
 * - toss: 토스페이먼츠 (테스트 키로 결제창 승인/취소까지 실제 API 호출)
 * 다른 PG로 바꿀 때는 이 인터페이스의 구현체만 추가한다.
 */
public interface PaymentGateway {

    /** 결제사 이름 (결제 기록의 pgProvider 에 저장). PG 가 없는 mock 이면 null */
    String provider();

    /** 프론트가 결제창을 띄울 때 쓰는 공개 키. PG 가 없으면 null */
    String clientKey();

    /** 결제창(위젯)이 요구하는 구매자 식별 키. 추측할 수 없는 값이어야 한다. PG 가 없으면 null */
    String customerKey(Long userId);

    /**
     * 결제창에서 인증이 끝난 결제를 최종 승인한다.
     * 승인에 실패하면 PaymentGatewayException — 이때는 돈이 빠져나가지 않은 상태다.
     */
    PgApproval approve(String paymentKey, String orderId, int amount);

    /**
     * 승인된 결제를 취소(환불)한다. cancelAmount 가 결제 금액보다 작으면 부분 환불.
     * idempotencyKey 가 같으면 PG 가 중복 취소를 막아준다 (재시도해도 한 번만 환불).
     * 실패하면 PaymentGatewayException.
     */
    void cancel(String paymentKey, int cancelAmount, String reason, String idempotencyKey);

    /** 승인 결과 — method/methodDetail 은 PG 가 알려준 실제 결제 수단 (모르면 null) */
    record PgApproval(String paymentKey, int totalAmount, PayMethod method, String methodDetail,
                      String receiptUrl, LocalDateTime approvedAt) {
    }
}
