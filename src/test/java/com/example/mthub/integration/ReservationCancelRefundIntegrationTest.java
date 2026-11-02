package com.example.mthub.integration;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.jayway.jsonpath.JsonPath;
import jakarta.persistence.EntityManager;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

// 예약 취소와 환불 흐름 — HTTP 요청부터 DB까지 실제로 통과시킨 뒤 롤백
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class ReservationCancelRefundIntegrationTest {

    private static final int PRICE = 200_000;

    @Autowired private MockMvc mockMvc;
    @Autowired private ObjectMapper objectMapper;
    @Autowired private EntityManager entityManager;

    private String hostToken;
    private String guestToken;
    private String strangerToken;
    private long optionId;

    @BeforeEach
    void setUp() throws Exception {
        String suffix = String.valueOf(System.nanoTime());
        hostToken = signupAndLogin("rf-host-" + suffix + "@test.com");
        guestToken = signupAndLogin("rf-guest-" + suffix + "@test.com");
        strangerToken = signupAndLogin("rf-stranger-" + suffix + "@test.com");

        long serviceId = createService(hostToken);
        optionId = addOption(serviceId, "객실A", PRICE, 10);
    }

    // ---------- 결제 전 취소 ----------

    @Test
    void 결제_전_예약은_환불_없이_취소된다() throws Exception {
        long reservationId = reserve(daysFromNow(10));

        String body = cancel(guestToken, reservationId, "일정이 바뀌었어요").andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<String>read(body, "$.data.reservationStatus")).isEqualTo("CANCELLED");
        assertThat(JsonPath.<String>read(body, "$.data.paymentStatus")).isEqualTo("PENDING");
        assertThat(JsonPath.<String>read(body, "$.data.cancelledBy")).isEqualTo("GUEST");
        assertThat(JsonPath.<Object>read(body, "$.data.refundAmount")).isNull();
        // 호스트에게 취소 알림
        assertThat(notificationsOf(hostToken, "RESERVATION_CANCELLED")).singleElement().asString().contains("예약을 취소했어요");
    }

    // ---------- 결제 후 게스트 취소: 남은 일수별 환불 ----------

    @Test
    void 이용_7일_전에_취소하면_전액_환불된다() throws Exception {
        long reservationId = reserveAndPay(daysFromNow(10));

        String body = cancel(guestToken, reservationId, null).andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<String>read(body, "$.data.paymentStatus")).isEqualTo("REFUNDED");
        assertThat(JsonPath.<Integer>read(body, "$.data.refundAmount")).isEqualTo(PRICE);
        assertThat(JsonPath.<String>read(body, "$.data.refundedAt")).isNotBlank();
        assertThat(JsonPath.<String>read(body, "$.data.reservationStatus")).isEqualTo("CANCELLED");
    }

    @Test
    void 이용_4일_전에_취소하면_일부만_환불된다() throws Exception {
        long reservationId = reserveAndPay(daysFromNow(4));

        String body = cancel(guestToken, reservationId, null).andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<String>read(body, "$.data.paymentStatus")).isEqualTo("PARTIAL_REFUNDED");
        assertThat(JsonPath.<Integer>read(body, "$.data.refundAmount")).isEqualTo(140_000);
    }

    @Test
    void 이용_당일에_취소하면_환불은_없고_예약만_취소된다() throws Exception {
        long reservationId = reserveAndPay(LocalDate.now());

        String body = cancel(guestToken, reservationId, null).andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<String>read(body, "$.data.reservationStatus")).isEqualTo("CANCELLED");
        assertThat(JsonPath.<String>read(body, "$.data.paymentStatus")).isEqualTo("PAID");
        assertThat(JsonPath.<Object>read(body, "$.data.refundAmount")).isNull();
    }

    // ---------- 호스트 취소 ----------

    @Test
    void 호스트가_취소하면_이용_당일이어도_전액_환불되고_게스트에게_알린다() throws Exception {
        long reservationId = reserveAndPay(LocalDate.now());

        String body = cancel(hostToken, reservationId, "시설 점검").andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<String>read(body, "$.data.cancelledBy")).isEqualTo("HOST");
        assertThat(JsonPath.<String>read(body, "$.data.paymentStatus")).isEqualTo("REFUNDED");
        assertThat(JsonPath.<Integer>read(body, "$.data.refundAmount")).isEqualTo(PRICE);
        assertThat(notificationsOf(guestToken, "RESERVATION_CANCELLED")).singleElement().asString()
                .contains("환불돼요", "200,000원");
    }

    // ---------- 취소할 수 없는 경우 ----------

    @Test
    void 이미_취소한_예약을_다시_취소하면_409이고_환불이_또_되지_않는다() throws Exception {
        long reservationId = reserveAndPay(daysFromNow(10));
        cancel(guestToken, reservationId, null).andExpect(status().isOk());

        cancel(guestToken, reservationId, null).andExpect(status().isConflict());
        cancel(hostToken, reservationId, null).andExpect(status().isConflict());

        String mine = mockMvc.perform(auth(get("/api/reservations/" + reservationId), guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<Integer>read(mine, "$.data.refundAmount")).isEqualTo(PRICE);
    }

    @Test
    void 이용이_시작된_예약은_취소할_수_없다() throws Exception {
        long reservationId = reserveAndPay(LocalDate.now().minusDays(1));

        cancel(guestToken, reservationId, null).andExpect(status().isBadRequest());
    }

    @Test
    void 예약_당사자가_아니면_취소할_수_없다() throws Exception {
        long reservationId = reserveAndPay(daysFromNow(10));

        cancel(strangerToken, reservationId, null).andExpect(status().isForbidden());
    }

    @Test
    void 취소한_예약은_결제할_수_없다() throws Exception {
        long reservationId = reserve(daysFromNow(10));
        cancel(guestToken, reservationId, null).andExpect(status().isOk());

        mockMvc.perform(auth(post("/api/payments/prepare"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("reservationId", reservationId, "method", "CARD"))))
                .andExpect(status().isBadRequest());
        mockMvc.perform(auth(patch("/api/reservations/" + reservationId + "/pay"), guestToken))
                .andExpect(status().isBadRequest());
    }

    // ---------- 환불 미리보기 ----------

    @Test
    void 환불_미리보기는_취소하기_전에_환불_금액을_알려준다() throws Exception {
        long reservationId = reserveAndPay(daysFromNow(4));

        String guestView = preview(guestToken, reservationId);
        assertThat(JsonPath.<Boolean>read(guestView, "$.data.cancellable")).isTrue();
        assertThat(JsonPath.<Boolean>read(guestView, "$.data.paid")).isTrue();
        assertThat(JsonPath.<Integer>read(guestView, "$.data.paidAmount")).isEqualTo(PRICE);
        assertThat(JsonPath.<Integer>read(guestView, "$.data.refundPercent")).isEqualTo(70);
        assertThat(JsonPath.<Integer>read(guestView, "$.data.refundAmount")).isEqualTo(140_000);
        assertThat(JsonPath.<Integer>read(guestView, "$.data.daysBeforeStart")).isEqualTo(4);

        // 호스트가 취소하면 전액이다
        String hostView = preview(hostToken, reservationId);
        assertThat(JsonPath.<Integer>read(hostView, "$.data.refundPercent")).isEqualTo(100);
        assertThat(JsonPath.<Integer>read(hostView, "$.data.refundAmount")).isEqualTo(PRICE);

        // 미리보기는 아무것도 바꾸지 않는다
        String mine = mockMvc.perform(auth(get("/api/reservations/" + reservationId), guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<String>read(mine, "$.data.reservationStatus")).isEqualTo("CONFIRMED");
    }

    @Test
    void 결제_전_예약과_취소불가_예약의_미리보기() throws Exception {
        long unpaid = reserve(daysFromNow(10));
        String unpaidView = preview(guestToken, unpaid);
        assertThat(JsonPath.<Boolean>read(unpaidView, "$.data.cancellable")).isTrue();
        assertThat(JsonPath.<Boolean>read(unpaidView, "$.data.paid")).isFalse();
        assertThat(JsonPath.<Integer>read(unpaidView, "$.data.refundAmount")).isZero();

        cancel(guestToken, unpaid, null).andExpect(status().isOk());
        String cancelledView = preview(guestToken, unpaid);
        assertThat(JsonPath.<Boolean>read(cancelledView, "$.data.cancellable")).isFalse();
        assertThat(JsonPath.<String>read(cancelledView, "$.data.reason")).contains("이미 취소");

        mockMvc.perform(auth(get("/api/reservations/" + unpaid + "/refund-preview"), strangerToken))
                .andExpect(status().isForbidden());
    }

    // ---------- 견적 수락으로 생긴 예약 ----------

    @Test
    void 결제로_완료된_견적_요청글은_예약을_취소하면_마감_상태로_돌아간다() throws Exception {
        long postId = createPost(guestToken);
        long quoteId = createQuote(hostToken, postId);
        mockMvc.perform(auth(patch("/api/quotes/" + quoteId + "/accept"), guestToken)).andExpect(status().isOk());
        long reservationId = reservationOfQuote(quoteId);
        payReservation(reservationId, 300_000);
        assertThat(postStatus(postId)).isEqualTo("COMPLETED");

        String body = cancel(guestToken, reservationId, null).andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<Integer>read(body, "$.data.refundAmount")).isEqualTo(300_000);
        assertThat(postStatus(postId)).isEqualTo("CLOSED");
    }

    // ---------- 취소하면 날짜가 다시 비어 추천에 나온다 (예약 중복 방지의 기반) ----------

    @Test
    void 취소한_예약은_호스트_예약_목록에서_취소_상태와_환불_금액으로_보인다() throws Exception {
        long reservationId = reserveAndPay(daysFromNow(10));
        cancel(guestToken, reservationId, "개인 사정").andExpect(status().isOk());

        String hostList = mockMvc.perform(auth(get("/api/reservations/host/me"), hostToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        String filter = "$.data[?(@.reservationId==" + reservationId + ")]";
        assertThat(JsonPath.<List<String>>read(hostList, filter + ".reservationStatus")).containsExactly("CANCELLED");
        assertThat(JsonPath.<List<String>>read(hostList, filter + ".cancelReason")).containsExactly("개인 사정");
        assertThat(JsonPath.<List<Integer>>read(hostList, filter + ".refundAmount")).containsExactly(PRICE);
    }

    // ---------- helpers ----------

    private LocalDate daysFromNow(int days) {
        return LocalDate.now().plusDays(days);
    }

    private long reserve(LocalDate start) throws Exception {
        String body = mockMvc.perform(auth(post("/api/reservations"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("optionId", optionId, "startDate", start.toString(),
                                "endDate", start.plusDays(1).toString(), "headcount", 4))))
                .andExpect(status().is2xxSuccessful()).andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.reservationId")).longValue();
    }

    private long reserveAndPay(LocalDate start) throws Exception {
        long reservationId = reserve(start);
        payReservation(reservationId, PRICE);
        return reservationId;
    }

    private void payReservation(long reservationId, int amount) throws Exception {
        String prepare = postJson("/api/payments/prepare", guestToken, Map.of("reservationId", reservationId, "method", "CARD"));
        String paymentId = JsonPath.read(prepare, "$.data.paymentId");
        postJson("/api/payments/confirm", guestToken, Map.of("paymentId", paymentId, "amount", amount));
    }

    private String postJson(String path, String token, Map<String, Object> body) throws Exception {
        return mockMvc.perform(auth(post(path), token).contentType(MediaType.APPLICATION_JSON).content(json(body)))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
    }

    private ResultActions cancel(String token, long reservationId, String reason) throws Exception {
        MockHttpServletRequestBuilder request = auth(patch("/api/reservations/" + reservationId + "/cancel"), token);
        if (reason != null) {
            request = request.contentType(MediaType.APPLICATION_JSON).content(json(Map.of("reason", reason)));
        }
        return mockMvc.perform(request);
    }

    private String preview(String token, long reservationId) throws Exception {
        return mockMvc.perform(auth(get("/api/reservations/" + reservationId + "/refund-preview"), token))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
    }

    private List<String> notificationsOf(String token, String type) throws Exception {
        entityManager.flush();
        String inbox = mockMvc.perform(auth(get("/api/notifications"), token))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        return JsonPath.read(inbox, "$.data[?(@.type=='" + type + "')].message");
    }

    private long createPost(String token) throws Exception {
        String body = mockMvc.perform(auth(post("/api/posts"), token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", "환불 테스트 요청", "content", "", "region", "청주", "category", "PENSION",
                                "headcount", 10, "budget", 300_000,
                                "startDate", daysFromNow(20).toString(), "endDate", daysFromNow(21).toString()))))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.postId")).longValue();
    }

    private long createQuote(String token, long postId) throws Exception {
        String body = mockMvc.perform(auth(post("/api/quotes"), token).param("postId", String.valueOf(postId))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("price", 300_000, "description", "견적입니다"))))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.quoteId")).longValue();
    }

    private long reservationOfQuote(long quoteId) throws Exception {
        String mine = mockMvc.perform(auth(get("/api/reservations/me"), guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        List<Number> ids = JsonPath.read(mine, "$.data[?(@.quoteId==" + quoteId + ")].reservationId");
        return ids.get(0).longValue();
    }

    private String postStatus(long postId) throws Exception {
        entityManager.flush();
        entityManager.clear();
        String body = mockMvc.perform(auth(get("/api/posts/" + postId), guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        return JsonPath.read(body, "$.data.status");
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
                        .content(json(Map.of("title", "환불 테스트 펜션", "description", "설명", "region", "충북 청주", "category", "PENSION"))))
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
