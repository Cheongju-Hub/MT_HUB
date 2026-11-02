package com.example.mthub.payment.gateway;

import com.example.mthub.payment.entity.PayMethod;
import com.example.mthub.payment.gateway.PaymentGateway.PgApproval;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.web.client.RestClient;

import java.nio.charset.StandardCharsets;
import java.time.LocalDateTime;
import java.util.Base64;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.header;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.jsonPath;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.method;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.requestTo;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withStatus;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withSuccess;

// 진짜 토스 서버 대신 가짜 서버로 요청 모양(인증 헤더, 본문, 멱등 키)과 응답/오류 해석을 확인한다
class TossPaymentGatewayTest {

    private static final String BASE = "https://api.tosspayments.com";
    private static final String CLIENT_KEY = "test_ck_dummy";
    private static final String SECRET_KEY = "test_sk_dummy";

    private MockRestServiceServer server;
    private TossPaymentGateway gateway;

    @BeforeEach
    void setUp() {
        RestClient.Builder builder = TossPaymentGateway.restClientBuilder(SECRET_KEY, BASE);
        server = MockRestServiceServer.bindTo(builder).build();
        gateway = new TossPaymentGateway(CLIENT_KEY, SECRET_KEY, builder.build());
    }

    @Test
    void 승인_요청은_시크릿키_Basic_인증과_멱등키_주문정보를_담아_보낸다() {
        String basic = "Basic " + Base64.getEncoder().encodeToString((SECRET_KEY + ":").getBytes(StandardCharsets.UTF_8));
        server.expect(requestTo(BASE + "/v1/payments/confirm"))
                .andExpect(method(HttpMethod.POST))
                .andExpect(header("Authorization", basic))
                .andExpect(header("Idempotency-Key", "confirm-pay_20261110_abc"))
                .andExpect(jsonPath("$.paymentKey").value("pk_123"))
                .andExpect(jsonPath("$.orderId").value("pay_20261110_abc"))
                .andExpect(jsonPath("$.amount").value(200_000))
                .andRespond(withSuccess(approvedCard(), MediaType.APPLICATION_JSON));

        PgApproval approval = gateway.approve("pk_123", "pay_20261110_abc", 200_000);

        assertThat(approval.paymentKey()).isEqualTo("pk_123");
        assertThat(approval.totalAmount()).isEqualTo(200_000);
        assertThat(approval.method()).isEqualTo(PayMethod.CARD);
        assertThat(approval.methodDetail()).isEqualTo("카드 · 3개월");
        assertThat(approval.receiptUrl()).isEqualTo("https://dashboard.tosspayments.com/receipt/redirection?transactionId=tx1");
        assertThat(approval.approvedAt()).isNotNull();
        server.verify();
    }

    @Test
    void 간편결제는_제공사에_따라_우리_결제수단으로_바뀐다() {
        server.expect(requestTo(BASE + "/v1/payments/confirm"))
                .andRespond(withSuccess("""
                        {"paymentKey":"pk_1","status":"DONE","totalAmount":50000,"method":"간편결제",
                         "easyPay":{"provider":"카카오페이","amount":50000},
                         "approvedAt":"2026-11-10T14:05:30+09:00"}""", MediaType.APPLICATION_JSON));

        PgApproval approval = gateway.approve("pk_1", "pay_x_1", 50_000);

        assertThat(approval.method()).isEqualTo(PayMethod.KAKAOPAY);
        assertThat(approval.methodDetail()).isEqualTo("카카오페이");
    }

    @Test
    void 승인시각은_서버_시간대로_바뀐다() {
        LocalDateTime parsed = TossPaymentGateway.parseApprovedAt("2026-11-10T14:05:30+09:00");
        LocalDateTime expected = java.time.OffsetDateTime.parse("2026-11-10T14:05:30+09:00")
                .atZoneSameInstant(java.time.ZoneId.systemDefault()).toLocalDateTime();

        assertThat(parsed).isEqualTo(expected);
        assertThat(TossPaymentGateway.parseApprovedAt(null)).isNotNull();
        assertThat(TossPaymentGateway.parseApprovedAt("잘못된 값")).isNotNull();
    }

    @Test
    void 모르는_결제수단은_수단을_바꾸지_않는다() {
        server.expect(requestTo(BASE + "/v1/payments/confirm"))
                .andRespond(withSuccess("""
                        {"paymentKey":"pk_1","status":"DONE","totalAmount":50000,"method":"문화상품권",
                         "approvedAt":"2026-11-10T14:05:30+09:00"}""", MediaType.APPLICATION_JSON));

        PgApproval approval = gateway.approve("pk_1", "pay_x_1", 50_000);

        assertThat(approval.method()).isNull();
        assertThat(approval.methodDetail()).isNull();
    }

    @Test
    void 승인_완료가_아니면_결제를_거절한다() {
        server.expect(requestTo(BASE + "/v1/payments/confirm"))
                .andRespond(withSuccess("""
                        {"paymentKey":"pk_1","status":"WAITING_FOR_DEPOSIT","totalAmount":50000,"method":"가상계좌"}""",
                        MediaType.APPLICATION_JSON));

        assertThatThrownBy(() -> gateway.approve("pk_1", "pay_x_1", 50_000))
                .isInstanceOfSatisfying(PaymentGatewayException.class, e -> {
                    assertThat(e.getCode()).isEqualTo("UNSUPPORTED_PAYMENT_STATUS");
                    assertThat(e.isUnavailable()).isFalse();
                });
    }

    @Test
    void 토스가_거절하면_코드와_메시지를_그대로_전달한다() {
        server.expect(requestTo(BASE + "/v1/payments/confirm"))
                .andRespond(withStatus(HttpStatus.BAD_REQUEST).contentType(MediaType.APPLICATION_JSON)
                        .body("{\"code\":\"REJECT_CARD_PAYMENT\",\"message\":\"한도 초과 혹은 잔액부족으로 결제에 실패했습니다.\"}"));

        assertThatThrownBy(() -> gateway.approve("pk_1", "pay_x_1", 50_000))
                .isInstanceOfSatisfying(PaymentGatewayException.class, e -> {
                    assertThat(e.getCode()).isEqualTo("REJECT_CARD_PAYMENT");
                    assertThat(e.getMessage()).contains("한도 초과");
                    assertThat(e.getHttpStatus()).isEqualTo(400);
                    assertThat(e.isUnavailable()).isFalse();
                });
    }

    @Test
    void 토스_서버_오류는_다시_시도할_수_있는_일시적_문제로_본다() {
        server.expect(requestTo(BASE + "/v1/payments/confirm"))
                .andRespond(withStatus(HttpStatus.INTERNAL_SERVER_ERROR).contentType(MediaType.APPLICATION_JSON)
                        .body("{\"code\":\"FAILED_INTERNAL_SYSTEM_PROCESSING\",\"message\":\"내부 시스템 처리 작업이 실패했습니다.\"}"));

        assertThatThrownBy(() -> gateway.approve("pk_1", "pay_x_1", 50_000))
                .isInstanceOfSatisfying(PaymentGatewayException.class, e -> assertThat(e.isUnavailable()).isTrue());
    }

    @Test
    void 오류_본문이_JSON이_아니어도_기본_문구로_처리한다() {
        server.expect(requestTo(BASE + "/v1/payments/confirm"))
                .andRespond(withStatus(HttpStatus.BAD_GATEWAY).body("<html>bad gateway</html>"));

        assertThatThrownBy(() -> gateway.approve("pk_1", "pay_x_1", 50_000))
                .isInstanceOfSatisfying(PaymentGatewayException.class, e -> {
                    assertThat(e.getCode()).isEqualTo("PG_ERROR");
                    assertThat(e.isUnavailable()).isTrue();
                });
    }

    @Test
    void 취소_요청은_금액과_사유_멱등키를_담아_보낸다() {
        server.expect(requestTo(BASE + "/v1/payments/pk_123/cancel"))
                .andExpect(method(HttpMethod.POST))
                .andExpect(header("Idempotency-Key", "refund-42"))
                .andExpect(jsonPath("$.cancelReason").value("고객 변심"))
                .andExpect(jsonPath("$.cancelAmount").value(140_000))
                .andRespond(withSuccess("{\"status\":\"PARTIAL_CANCELED\"}", MediaType.APPLICATION_JSON));

        gateway.cancel("pk_123", 140_000, "고객 변심", "refund-42");

        server.verify();
    }

    @Test
    void 이미_취소된_결제를_다시_취소해도_성공으로_본다() {
        server.expect(requestTo(BASE + "/v1/payments/pk_123/cancel"))
                .andRespond(withStatus(HttpStatus.BAD_REQUEST).contentType(MediaType.APPLICATION_JSON)
                        .body("{\"code\":\"ALREADY_CANCELED_PAYMENT\",\"message\":\"이미 취소된 결제 입니다.\"}"));

        gateway.cancel("pk_123", 140_000, "고객 변심", "refund-42");

        server.verify();
    }

    @Test
    void 취소가_거절되면_예외로_알린다() {
        server.expect(requestTo(BASE + "/v1/payments/pk_123/cancel"))
                .andRespond(withStatus(HttpStatus.BAD_REQUEST).contentType(MediaType.APPLICATION_JSON)
                        .body("{\"code\":\"INVALID_CANCEL_AMOUNT\",\"message\":\"취소 금액이 잘못되었습니다.\"}"));

        assertThatThrownBy(() -> gateway.cancel("pk_123", 999_999, "고객 변심", "refund-42"))
                .isInstanceOfSatisfying(PaymentGatewayException.class,
                        e -> assertThat(e.getCode()).isEqualTo("INVALID_CANCEL_AMOUNT"));
    }

    @Test
    void 구매자_키는_사용자마다_다르고_항상_같으며_시크릿키_없이는_추측할_수_없다() {
        String first = gateway.customerKey(1L);

        assertThat(gateway.customerKey(1L)).isEqualTo(first);
        assertThat(gateway.customerKey(2L)).isNotEqualTo(first);
        assertThat(first).startsWith("cust_").doesNotContain(SECRET_KEY).hasSize(37);

        TossPaymentGateway other = new TossPaymentGateway(CLIENT_KEY, "test_sk_other", RestClient.create());
        assertThat(other.customerKey(1L)).isNotEqualTo(first);
    }

    @Test
    void 키가_없으면_토스를_선택한_상태로_기동하지_않는다() {
        assertThatThrownBy(() -> new TossPaymentGateway("", SECRET_KEY, RestClient.create()))
                .isInstanceOf(IllegalStateException.class).hasMessageContaining("TOSS_CLIENT_KEY");
        assertThatThrownBy(() -> new TossPaymentGateway(CLIENT_KEY, " ", RestClient.create()))
                .isInstanceOf(IllegalStateException.class);
    }

    @Test
    void 공개용_정보는_PG_이름과_클라이언트_키다() {
        assertThat(gateway.provider()).isEqualTo("TOSS");
        assertThat(gateway.clientKey()).isEqualTo(CLIENT_KEY);
    }

    private String approvedCard() {
        return """
                {"paymentKey":"pk_123","orderId":"pay_20261110_abc","status":"DONE","totalAmount":200000,
                 "method":"카드","card":{"installmentPlanMonths":3,"issuerCode":"11"},
                 "receipt":{"url":"https://dashboard.tosspayments.com/receipt/redirection?transactionId=tx1"},
                 "approvedAt":"2026-11-10T14:05:30+09:00"}""";
    }
}
