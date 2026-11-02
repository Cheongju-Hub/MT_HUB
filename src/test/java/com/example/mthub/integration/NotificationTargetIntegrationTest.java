package com.example.mthub.integration;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.jayway.jsonpath.JsonPath;
import jakarta.persistence.EntityManager;
import net.minidev.json.JSONArray;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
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

// 알림을 눌렀을 때 이동할 대상(targetType/targetId)이 알림 종류별로 맞게 담기는지 — HTTP 요청부터 DB까지 실제로 통과시킨 뒤 롤백
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class NotificationTargetIntegrationTest {

    @Autowired private MockMvc mockMvc;
    @Autowired private ObjectMapper objectMapper;
    @Autowired private EntityManager entityManager;

    private String hostToken;
    private String guestToken;
    private String otherHostToken;
    private long serviceId;
    private long optionId;

    @BeforeEach
    void setUp() throws Exception {
        String suffix = String.valueOf(System.nanoTime());
        hostToken = signupAndLogin("nt-host-" + suffix + "@test.com");
        guestToken = signupAndLogin("nt-guest-" + suffix + "@test.com");
        otherHostToken = signupAndLogin("nt-other-" + suffix + "@test.com");

        String service = mockMvc.perform(auth(post("/api/services"), hostToken).contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", "알림 펜션", "description", "설명", "region", "충북 청주", "category", "PENSION"))))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        serviceId = ((Number) JsonPath.read(service, "$.data.serviceId")).longValue();
        String option = mockMvc.perform(auth(post("/api/services/" + serviceId + "/options"), hostToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("name", "객실A", "price", 200_000, "capacity", 10))))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        optionId = ((Number) JsonPath.read(option, "$.data.optionId")).longValue();
    }

    @Test
    void 견적_도착_수락_거절_알림은_요청글로_이동한다() throws Exception {
        long postId = createPost(guestToken, "알림 요청글");
        long accepted = createQuote(hostToken, postId);
        long rejected = createQuote(otherHostToken, postId);

        // 견적이 도착하면 글쓴이(게스트)에게, 요청글 상세로
        assertTarget(guestToken, "QUOTE_RECEIVED", "POST", postId, 2);

        mockMvc.perform(auth(patch("/api/quotes/" + rejected + "/reject"), guestToken)).andExpect(status().isOk());
        assertTarget(otherHostToken, "QUOTE_REJECTED", "POST", postId, 1);
        mockMvc.perform(auth(patch("/api/quotes/" + accepted + "/accept"), guestToken)).andExpect(status().isOk());
        assertTarget(hostToken, "QUOTE_ACCEPTED", "POST", postId, 1);
    }

    @Test
    void 새_요청글_키워드_알림은_요청글로_이동한다() throws Exception {
        mockMvc.perform(auth(post("/api/keyword-alerts"), hostToken).contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("keyword", "가평독채"))))
                .andExpect(status().isCreated());

        long postId = createPost(guestToken, "가평독채 구해요");

        assertTarget(hostToken, "KEYWORD_POST_MATCHED", "POST", postId, 1);
    }

    @Test
    void 결제와_취소_알림은_예약으로_이동한다() throws Exception {
        long reservationId = reserve(LocalDate.now().plusDays(10));
        payReservation(reservationId);

        // 호스트에게 결제 완료 알림
        assertTarget(hostToken, "RESERVATION_CONFIRMED", "RESERVATION", reservationId, 1);

        // 게스트가 취소하면 호스트에게
        mockMvc.perform(auth(patch("/api/reservations/" + reservationId + "/cancel"), guestToken)).andExpect(status().isOk());
        assertTarget(hostToken, "RESERVATION_CANCELLED", "RESERVATION", reservationId, 1);

        // 호스트가 취소하면 게스트에게
        long second = reserve(LocalDate.now().plusDays(20));
        mockMvc.perform(auth(patch("/api/reservations/" + second + "/cancel"), hostToken)).andExpect(status().isOk());
        assertTarget(guestToken, "RESERVATION_CANCELLED", "RESERVATION", second, 1);
    }

    @Test
    void 리뷰_알림은_서비스_상세로_이동한다() throws Exception {
        long reservationId = reserve(LocalDate.now().plusDays(10));
        mockMvc.perform(auth(patch("/api/reservations/" + reservationId + "/confirm"), hostToken)).andExpect(status().isOk());

        mockMvc.perform(auth(post("/api/reviews"), guestToken).contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("reservationId", reservationId, "rating", 5, "content", "좋아요"))))
                .andExpect(status().isCreated());

        assertTarget(hostToken, "REVIEW_RECEIVED", "SERVICE", serviceId, 1);
    }

    @Test
    void 견적으로_생긴_예약의_리뷰_알림은_이동_대상이_없다() throws Exception {
        long postId = createPost(guestToken, "견적 리뷰 요청");
        long quoteId = createQuote(hostToken, postId);
        mockMvc.perform(auth(patch("/api/quotes/" + quoteId + "/accept"), guestToken)).andExpect(status().isOk());
        String mine = mockMvc.perform(auth(get("/api/reservations/me"), guestToken)).andReturn().getResponse().getContentAsString();
        long reservationId = ((Number) ((JSONArray) JsonPath.read(mine, "$.data[?(@.quoteId==" + quoteId + ")].reservationId")).get(0)).longValue();

        mockMvc.perform(auth(post("/api/reviews"), guestToken).contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("reservationId", reservationId, "rating", 4, "content", "좋아요"))))
                .andExpect(status().isCreated());

        String inbox = notifications(hostToken);
        List<String> types = JsonPath.read(inbox, "$.data[?(@.type=='REVIEW_RECEIVED')].type");
        assertThat(types).hasSize(1);
        assertThat(JsonPath.<List<Object>>read(inbox, "$.data[?(@.type=='REVIEW_RECEIVED')].targetType")).containsExactly((Object) null);
        assertThat(JsonPath.<List<Object>>read(inbox, "$.data[?(@.type=='REVIEW_RECEIVED')].targetId")).containsExactly((Object) null);
    }

    @Test
    void 채팅_메시지_알림은_채팅방으로_이동한다() throws Exception {
        long postId = createPost(guestToken, "채팅 요청글");
        createQuote(hostToken, postId); // 견적을 내면 채팅방이 만들어진다
        String rooms = mockMvc.perform(auth(get("/api/chatrooms"), guestToken)).andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        long chatroomId = ((Number) JsonPath.read(rooms, "$.data[0].chatroomId")).longValue();

        mockMvc.perform(auth(post("/api/chatrooms/" + chatroomId + "/messages"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON).content(json(Map.of("content", "안녕하세요"))))
                .andExpect(status().is2xxSuccessful());

        assertTarget(hostToken, "MESSAGE_RECEIVED", "CHAT_ROOM", chatroomId, 1);
    }

    // ---------- helpers ----------

    private void assertTarget(String token, String type, String targetType, long targetId, int expectedCount) throws Exception {
        String inbox = notifications(token);
        String filter = "$.data[?(@.type=='" + type + "')]";
        assertThat(JsonPath.<List<String>>read(inbox, filter + ".type")).hasSize(expectedCount);
        List<Object> types = JsonPath.read(inbox, filter + ".targetType");
        List<Number> ids = JsonPath.read(inbox, filter + ".targetId");
        assertThat(types).containsOnly(targetType);
        assertThat(ids).extracting(Number::longValue).containsOnly(targetId);
    }

    private String notifications(String token) throws Exception {
        entityManager.flush();
        return mockMvc.perform(auth(get("/api/notifications"), token)).andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
    }

    private long reserve(LocalDate start) throws Exception {
        String body = mockMvc.perform(auth(post("/api/reservations"), guestToken).contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("optionId", optionId, "startDate", start.toString(),
                                "endDate", start.plusDays(1).toString(), "headcount", 4))))
                .andExpect(status().is2xxSuccessful()).andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.reservationId")).longValue();
    }

    private void payReservation(long reservationId) throws Exception {
        String prepare = mockMvc.perform(auth(post("/api/payments/prepare"), guestToken).contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("reservationId", reservationId, "method", "CARD"))))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        String paymentId = JsonPath.read(prepare, "$.data.paymentId");
        mockMvc.perform(auth(post("/api/payments/confirm"), guestToken).contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("paymentId", paymentId, "amount", 200_000))))
                .andExpect(status().isOk());
    }

    private long createPost(String token, String title) throws Exception {
        String body = mockMvc.perform(auth(post("/api/posts"), token).contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", title, "content", "", "region", "청주", "category", "PENSION",
                                "headcount", 10, "budget", 300_000,
                                "startDate", LocalDate.now().plusDays(30).toString(),
                                "endDate", LocalDate.now().plusDays(31).toString()))))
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

    private String signupAndLogin(String email) throws Exception {
        mockMvc.perform(post("/api/users/signup").contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("email", email, "password", "password123", "name", "통합테스트"))))
                .andExpect(status().is2xxSuccessful());
        String login = mockMvc.perform(post("/api/users/login").contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("email", email, "password", "password123"))))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        return JsonPath.read(login, "$.data.token");
    }

    private MockHttpServletRequestBuilder auth(MockHttpServletRequestBuilder builder, String token) {
        return builder.header("Authorization", "Bearer " + token);
    }

    private String json(Object value) throws Exception {
        return objectMapper.writeValueAsString(value);
    }
}
