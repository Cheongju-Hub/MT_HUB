package com.example.mthub.payment.dto;

import com.example.mthub.payment.entity.PayMethod;
import jakarta.validation.constraints.NotNull;

// amount 는 화면에 보이는 금액일 뿐이고, 실제 결제 금액은 서버가 예약 정보로 다시 계산한다
public record PaymentPrepareRequest(
        @NotNull Long reservationId,
        @NotNull PayMethod method,
        Integer amount,
        String cardCompany,
        Integer installment
) {
}
