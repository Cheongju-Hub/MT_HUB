package com.example.mthub.payment.gateway;

import lombok.Getter;

/** PG 호출 실패 — code/message 는 PG 가 준 값(사용자에게 보여줘도 되는 한글 문구인 경우가 많다) */
@Getter
public class PaymentGatewayException extends RuntimeException {

    private final String code;
    private final int httpStatus;
    private final boolean unavailable; // PG 서버 오류, 시간 초과 등 — 같은 요청을 다시 보내도 되는 일시적 문제

    public PaymentGatewayException(String code, String message, int httpStatus, boolean unavailable) {
        super(message);
        this.code = code;
        this.httpStatus = httpStatus;
        this.unavailable = unavailable;
    }
}
