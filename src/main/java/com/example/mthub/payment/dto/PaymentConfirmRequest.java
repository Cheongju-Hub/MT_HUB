package com.example.mthub.payment.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;

public record PaymentConfirmRequest(
        @NotBlank String paymentId,
        String paymentKey,
        @NotNull Integer amount
) {
}
