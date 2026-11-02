package com.example.mthub.integration;

import com.example.mthub.payment.entity.PayMethod;
import com.example.mthub.payment.gateway.PaymentGateway;
import com.example.mthub.payment.gateway.PaymentGateway.PgApproval;
import com.example.mthub.payment.gateway.PaymentGatewayException;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.jayway.jsonpath.JsonPath;
import jakarta.persistence.EntityManager;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.BDDMockito.given;
import static org.mockito.Mockito.doReturn;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

// 토스페이먼츠로 결제/환불하는 흐름 — PG(PaymentGateway)만 가짜로 바꾸고 나머지는 HTTP 요청부터 DB까지 실제로 통과시킨 뒤 롤백
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class TossPaymentFlowIntegrationTest {

    private static final int PRICE = 200_000;

    @Autowired private MockMvc mockMvc;
    @Autowired private ObjectMapper objectMapper;
    @Autowired private EntityManager entityManager;
    @MockitoBean private PaymentGateway paymentGateway;

    private String hostToken;
    private String guestToken;
    private long optionId;

    @BeforeEach
    void setUp() throws Exception {
        String suffix = String.valueOf(System.nanoTime());
        hostToken = signupAndLogin("tp-host-" + suffix + "@test.com");
        guestToken = signupAndLogin("tp-guest-" + suffix + "@test.com");
        long serviceId = createService(hostToken);
        optionId = addOption(serviceId, "객실A", PRICE, 10);

        given(paymentGateway.provider()).willReturn("TOSS");
        given(paymentGateway.clientKey()).willReturn("test_ck_dummy");
        given(paymentGateway.customerKey(any())).willReturn("cust_abc");
    }

    @Test
    void 결제_준비는_결제창에_필요한_PG_정보를_내려준다() throws Exception {
        long reservationId = reserve(LocalDate.now().plusDays(10));

        String prepare = prepare(reservationId);

        assertThat(JsonPath.<String>read(prepare, "$.data.pgProvider")).isEqualTo("TOSS");
        assertThat(JsonPath.<String>read(prepare, "$.data.clientKey")).isEqualTo("test_ck_dummy");
        assertThat(JsonPath.<String>read(prepare, "$.data.customerKey")).isEqualTo("cust_abc");
        assertThat(JsonPath.<String>read(prepare, "$.data.paymentId")).matches("[A-Za-z0-9_-]{6,64}"); // 토스 orderId 규칙
        assertThat(JsonPath.<Integer>read(prepare, "$.data.amount")).isEqualTo(PRICE);
    }

    @Test
    void 승인하면_PG가_알려준_수단과_영수증이_저장되고_예약이_확정된다() throws Exception {
        long reservationId = reserve(LocalDate.now().plusDays(10));
        String orderId = JsonPath.read(prepare(reservationId), "$.data.paymentId");
        given(paymentGateway.approve("pk_123", orderId, PRICE)).willReturn(new PgApproval(
                "pk_123", PRICE, PayMethod.KAKAOPAY, "카카오페이", "https://receipt.example/tx1", LocalDateTime.now()));

        String confirm = confirm(orderId, "pk_123", PRICE).andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<String>read(confirm, "$.data.method")).isEqualTo("KAKAOPAY");
        assertThat(JsonPath.<String>read(confirm, "$.data.methodDetail")).isEqualTo("카카오페이");
        assertThat(JsonPath.<String>read(confirm, "$.data.receiptUrl")).isEqualTo("https://receipt.example/tx1");
        assertThat(reservationField(reservationId, "paymentStatus")).isEqualTo("PAID");
        assertThat(reservationField(reservationId, "reservationStatus")).isEqualTo("CONFIRMED");
    }

    @Test
    void 결제창_인증_정보_없이_승인하면_PG를_부르지_않고_400이다() throws Exception {
        long reservationId = reserve(LocalDate.now().plusDays(10));
        String orderId = JsonPath.read(prepare(reservationId), "$.data.paymentId");

        confirm(orderId, null, PRICE).andExpect(status().isBadRequest());

        verify(paymentGateway, never()).approve(any(), any(), anyInt());
        assertThat(reservationField(reservationId, "paymentStatus")).isEqualTo("PENDING");
    }

    @Test
    void 화면이_보낸_금액이_다르면_PG를_부르지_않고_거절한다() throws Exception {
        long reservationId = reserve(LocalDate.now().plusDays(10));
        String orderId = JsonPath.read(prepare(reservationId), "$.data.paymentId");

        confirm(orderId, "pk_123", 1).andExpect(status().isBadRequest());

        verify(paymentGateway, never()).approve(any(), any(), anyInt());
    }

    @Test
    void PG가_승인을_거절하면_사유를_알려주고_예약은_결제_전으로_남는다() throws Exception {
        long reservationId = reserve(LocalDate.now().plusDays(10));
        String orderId = JsonPath.read(prepare(reservationId), "$.data.paymentId");
        given(paymentGateway.approve(any(), any(), anyInt())).willThrow(
                new PaymentGatewayException("REJECT_CARD_PAYMENT", "한도 초과로 결제에 실패했습니다.", 400, false));

        String body = confirm(orderId, "pk_123", PRICE).andExpect(status().isBadRequest())
                .andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<String>read(body, "$.message")).contains("결제 승인에 실패했어요", "한도 초과");
        assertThat(reservationField(reservationId, "paymentStatus")).isEqualTo("PENDING");

        // 같은 주문으로 다시 결제하면 승인된다
        doReturn(new PgApproval("pk_456", PRICE, PayMethod.CARD, "카드 · 일시불", null, LocalDateTime.now()))
                .when(paymentGateway).approve("pk_456", orderId, PRICE);
        confirm(orderId, "pk_456", PRICE).andExpect(status().isOk());
        assertThat(reservationField(reservationId, "paymentStatus")).isEqualTo("PAID");
    }

    @Test
    void PG에_연결할_수_없으면_502로_알린다() throws Exception {
        long reservationId = reserve(LocalDate.now().plusDays(10));
        String orderId = JsonPath.read(prepare(reservationId), "$.data.paymentId");
        given(paymentGateway.approve(any(), any(), anyInt())).willThrow(
                new PaymentGatewayException("PG_UNREACHABLE", "결제사와 연결하지 못했어요.", 503, true));

        confirm(orderId, "pk_123", PRICE).andExpect(status().isBadGateway());

        assertThat(reservationField(reservationId, "paymentStatus")).isEqualTo("PENDING");
    }

    @Test
    void PG가_다른_금액으로_승인하면_승인을_취소하고_거절한다() throws Exception {
        long reservationId = reserve(LocalDate.now().plusDays(10));
        String orderId = JsonPath.read(prepare(reservationId), "$.data.paymentId");
        given(paymentGateway.approve(any(), any(), anyInt())).willReturn(new PgApproval(
                "pk_123", PRICE - 1, null, null, null, LocalDateTime.now()));

        confirm(orderId, "pk_123", PRICE).andExpect(status().isBadRequest());

        verify(paymentGateway).cancel(eq("pk_123"), eq(PRICE - 1), anyString(), eq("autocancel-" + orderId));
        assertThat(reservationField(reservationId, "paymentStatus")).isEqualTo("PENDING");
    }

    // ---------- 환불 ----------

    @Test
    void 취소하면_환불_금액만큼_PG에_취소를_요청하고_예약에_반영한다() throws Exception {
        long reservationId = reserveAndPay(LocalDate.now().plusDays(4), "pk_123");

        String body = cancel(guestToken, reservationId, "일정 변경").andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();

        // 4일 전 취소는 70% 환불
        verify(paymentGateway).cancel("pk_123", 140_000, "일정 변경", "refund-" + reservationId);
        assertThat(JsonPath.<String>read(body, "$.data.paymentStatus")).isEqualTo("PARTIAL_REFUNDED");
        assertThat(JsonPath.<Integer>read(body, "$.data.refundAmount")).isEqualTo(140_000);
    }

    @Test
    void 호스트가_취소하면_전액을_PG에_취소_요청한다() throws Exception {
        long reservationId = reserveAndPay(LocalDate.now(), "pk_123");

        cancel(hostToken, reservationId, null).andExpect(status().isOk());

        verify(paymentGateway).cancel("pk_123", PRICE, "예약 취소", "refund-" + reservationId);
    }

    @Test
    void 환불금액이_0원이면_PG에_취소를_요청하지_않는다() throws Exception {
        long reservationId = reserveAndPay(LocalDate.now(), "pk_123"); // 이용 당일 게스트 취소 = 환불 없음

        cancel(guestToken, reservationId, null).andExpect(status().isOk());

        verify(paymentGateway, never()).cancel(any(), anyInt(), any(), any());
    }

    @Test
    void PG_환불이_실패하면_예약은_취소되지_않고_그대로_남는다() throws Exception {
        long reservationId = reserveAndPay(LocalDate.now().plusDays(10), "pk_123");
        doThrow(new PaymentGatewayException("PG_UNREACHABLE", "결제사와 연결하지 못했어요.", 503, true))
                .when(paymentGateway).cancel(any(), anyInt(), any(), any());

        cancel(guestToken, reservationId, null).andExpect(status().isBadGateway());

        assertThat(reservationField(reservationId, "reservationStatus")).isEqualTo("CONFIRMED");
        assertThat(reservationField(reservationId, "paymentStatus")).isEqualTo("PAID");
    }

    @Test
    void PG가_환불을_거절하면_사유를_알려주고_예약은_그대로다() throws Exception {
        long reservationId = reserveAndPay(LocalDate.now().plusDays(10), "pk_123");
        doThrow(new PaymentGatewayException("INVALID_CANCEL_AMOUNT", "취소 금액이 잘못되었습니다.", 400, false))
                .when(paymentGateway).cancel(any(), anyInt(), any(), any());

        String body = cancel(guestToken, reservationId, null).andExpect(status().isBadGateway())
                .andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<String>read(body, "$.message")).contains("환불 처리에 실패했어요", "취소 금액이 잘못");
        assertThat(reservationField(reservationId, "reservationStatus")).isEqualTo("CONFIRMED");
    }

    // ---------- helpers ----------

    private long reserveAndPay(LocalDate start, String paymentKey) throws Exception {
        long reservationId = reserve(start);
        String orderId = JsonPath.read(prepare(reservationId), "$.data.paymentId");
        given(paymentGateway.approve(paymentKey, orderId, PRICE)).willReturn(new PgApproval(
                paymentKey, PRICE, PayMethod.CARD, "카드 · 일시불", null, LocalDateTime.now()));
        confirm(orderId, paymentKey, PRICE).andExpect(status().isOk());
        return reservationId;
    }

    private long reserve(LocalDate start) throws Exception {
        String body = mockMvc.perform(auth(post("/api/reservations"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("optionId", optionId, "startDate", start.toString(),
                                "endDate", start.plusDays(1).toString(), "headcount", 4))))
                .andExpect(status().is2xxSuccessful()).andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.reservationId")).longValue();
    }

    private String prepare(long reservationId) throws Exception {
        return mockMvc.perform(auth(post("/api/payments/prepare"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("reservationId", reservationId, "method", "CARD"))))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
    }

    private ResultActions confirm(String orderId, String paymentKey, int amount) throws Exception {
        Map<String, Object> body = new java.util.HashMap<>();
        body.put("paymentId", orderId);
        body.put("amount", amount);
        if (paymentKey != null) {
            body.put("paymentKey", paymentKey);
        }
        return mockMvc.perform(auth(post("/api/payments/confirm"), guestToken)
                .contentType(MediaType.APPLICATION_JSON).content(json(body)));
    }

    private ResultActions cancel(String token, long reservationId, String reason) throws Exception {
        MockHttpServletRequestBuilder request = auth(patch("/api/reservations/" + reservationId + "/cancel"), token);
        if (reason != null) {
            request = request.contentType(MediaType.APPLICATION_JSON).content(json(Map.of("reason", reason)));
        }
        return mockMvc.perform(request);
    }

    private String reservationField(long reservationId, String field) throws Exception {
        entityManager.flush();
        String body = mockMvc.perform(auth(get("/api/reservations/" + reservationId), guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        return JsonPath.read(body, "$.data." + field);
    }

    private String signupAndLogin(String email) throws Exception {
        mockMvc.perform(post("/api/users/signup")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("email", email, "password", "password123", "name", "통합테스트"))))
                .andExpect(status().is2xxSuccessful());
        String login = mockMvc.perform(post("/api/users/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("email", email, "password", "password123"))))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        return JsonPath.read(login, "$.data.token");
    }

    private long createService(String token) throws Exception {
        String body = mockMvc.perform(auth(post("/api/services"), token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", "토스 결제 테스트 펜션", "description", "설명", "region", "충북 청주", "category", "PENSION"))))
                .andExpect(status().is2xxSuccessful()).andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.serviceId")).longValue();
    }

    private long addOption(long serviceId, String name, int price, int capacity) throws Exception {
        String body = mockMvc.perform(auth(post("/api/services/" + serviceId + "/options"), hostToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("name", name, "price", price, "capacity", capacity))))
                .andExpect(status().is2xxSuccessful()).andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.optionId")).longValue();
    }

    private MockHttpServletRequestBuilder auth(MockHttpServletRequestBuilder builder, String token) {
        return builder.header("Authorization", "Bearer " + token);
    }

    private String json(Object value) throws Exception {
        return objectMapper.writeValueAsString(value);
    }
}
