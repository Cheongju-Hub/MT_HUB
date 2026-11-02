package com.example.mthub.payment.gateway;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;

import static org.assertj.core.api.Assertions.assertThat;

// payment.provider=toss 로 설정하면 토스 구현체가 실제로 선택되어 앱이 기동하는지 (설정 연결 확인)
@SpringBootTest(properties = {
        "payment.provider=toss",
        "toss.client-key=test_ck_dummy",
        "toss.secret-key=test_sk_dummy"
})
class TossGatewayWiringTest {

    @Autowired private PaymentGateway paymentGateway;

    @Test
    void provider_설정이_toss면_토스_구현체가_쓰인다() {
        assertThat(paymentGateway).isInstanceOf(TossPaymentGateway.class);
        assertThat(paymentGateway.provider()).isEqualTo("TOSS");
        assertThat(paymentGateway.clientKey()).isEqualTo("test_ck_dummy");
    }
}
