package com.example.mthub.payment.entity;

// 프론트 결제 수단 코드와 동일 (docs/payment_api.md)
public enum PayMethod {
    KAKAOPAY("카카오페이"),
    NAVERPAY("네이버페이"),
    TOSSPAY("토스페이"),
    CARD("신용·체크카드"),
    TRANSFER("계좌이체"),
    MOBILE("휴대폰 결제");

    private final String label;

    PayMethod(String label) {
        this.label = label;
    }

    public String getLabel() {
        return label;
    }
}
