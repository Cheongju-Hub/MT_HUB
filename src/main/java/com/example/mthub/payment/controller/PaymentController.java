package com.example.mthub.payment.controller;

import com.example.mthub.common.ApiResponse;
import com.example.mthub.payment.dto.PaymentConfirmRequest;
import com.example.mthub.payment.dto.PaymentPrepareRequest;
import com.example.mthub.payment.dto.PaymentPrepareResponse;
import com.example.mthub.payment.dto.PaymentReceiptResponse;
import com.example.mthub.payment.service.PaymentService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/payments")
@RequiredArgsConstructor
public class PaymentController {

    private final PaymentService paymentService;

    @PostMapping("/prepare")
    public ResponseEntity<ApiResponse<PaymentPrepareResponse>> prepare(
            @AuthenticationPrincipal Long userId,
            @Valid @RequestBody PaymentPrepareRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(paymentService.prepare(userId, request)));
    }

    @PostMapping("/confirm")
    public ResponseEntity<ApiResponse<PaymentReceiptResponse>> confirm(
            @AuthenticationPrincipal Long userId,
            @Valid @RequestBody PaymentConfirmRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(paymentService.confirm(userId, request)));
    }
}
