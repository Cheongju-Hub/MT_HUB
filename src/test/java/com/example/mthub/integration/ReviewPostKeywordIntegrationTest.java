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
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

// 리뷰 알림/정렬, 결제 후 요청글 완료 상태, 새 요청글 키워드 알림 — HTTP 요청부터 DB까지 실제로 통과시킨 뒤 롤백
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class ReviewPostKeywordIntegrationTest {

    @Autowired private MockMvc mockMvc;
    @Autowired private ObjectMapper objectMapper;
    @Autowired private EntityManager entityManager;

    private String hostToken;
    private String guestToken;
    private String otherToken;
    private long otherId;
    private long optionId;

    @BeforeEach
    void setUp() throws Exception {
        String suffix = String.valueOf(System.nanoTime());
        hostToken = signupAndLogin("rk-host-" + suffix + "@test.com");
        guestToken = signupAndLogin("rk-guest-" + suffix + "@test.com");
        otherToken = signupAndLogin("rk-other-" + suffix + "@test.com");
        otherId = myId(otherToken);

        long serviceId = createService(hostToken, "리뷰 테스트 펜션");
        optionId = addOption(serviceId, "객실A", 200_000, 10);
    }

    // ---------- 리뷰 알림 ----------

    @Test
    void 리뷰를_작성하면_호스트에게_알림이_간다() throws Exception {
        long reservationId = confirmedReservation(LocalDate.of(2027, 1, 10));

        review(reservationId, 5, "아주 좋았어요");

        String inbox = mockMvc.perform(auth(get("/api/notifications"), hostToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<String>>read(inbox, "$.data[?(@.type=='REVIEW_RECEIVED')].message"))
                .singleElement().asString().contains("리뷰 테스트 펜션", "5점");
    }

    // ---------- 리뷰 정렬 ----------

    @Test
    void 리뷰는_최신순_별점순으로_정렬할_수_있다() throws Exception {
        long hostId = hostId();
        review(confirmedReservation(LocalDate.of(2027, 2, 1)), 3, "보통");
        review(confirmedReservation(LocalDate.of(2027, 2, 3)), 5, "최고");
        review(confirmedReservation(LocalDate.of(2027, 2, 5)), 1, "별로");
        entityManager.flush();
        entityManager.clear();

        // 기본값은 최신순 — 마지막에 쓴 리뷰가 먼저
        assertThat(ratings(hostId, null)).containsExactly(1, 5, 3);
        assertThat(ratings(hostId, "LATEST")).containsExactly(1, 5, 3);
        assertThat(ratings(hostId, "RATING_DESC")).containsExactly(5, 3, 1);
        assertThat(ratings(hostId, "RATING_ASC")).containsExactly(1, 3, 5);
    }

    @Test
    void 알_수_없는_정렬_값은_400으로_거절한다() throws Exception {
        mockMvc.perform(auth(get("/api/reviews/host/" + hostId()), guestToken).param("sort", "BEST"))
                .andExpect(status().isBadRequest());
    }

    // ---------- 요청글 완료 상태 ----------

    @Test
    void 견적을_수락하면_마감_결제까지_끝나면_완료로_바뀐다() throws Exception {
        long postId = createPost(guestToken, "청주 워크숍 펜션 구해요", "청주", "PENSION");
        long quoteId = createQuote(hostToken, postId);
        assertThat(postStatus(postId)).isEqualTo("RECRUITING");

        mockMvc.perform(auth(patch("/api/quotes/" + quoteId + "/accept"), guestToken)).andExpect(status().isOk());
        assertThat(postStatus(postId)).isEqualTo("CLOSED");

        // 수락으로 생긴 예약을 결제하면 요청글이 완료로 바뀐다
        long reservationId = reservationOfQuote(quoteId);
        String prepare = pay("/api/payments/prepare", guestToken, Map.of("reservationId", reservationId, "method", "CARD"));
        String paymentId = JsonPath.read(prepare, "$.data.paymentId");
        pay("/api/payments/confirm", guestToken, Map.of("paymentId", paymentId, "amount", 300_000));

        assertThat(postStatus(postId)).isEqualTo("COMPLETED");
    }

    @Test
    void 완료된_글은_수정하거나_다시_마감할_수_없다() throws Exception {
        long postId = createPost(guestToken, "완료될 요청", "청주", "PENSION");
        long quoteId = createQuote(hostToken, postId);
        mockMvc.perform(auth(patch("/api/quotes/" + quoteId + "/accept"), guestToken)).andExpect(status().isOk());
        long reservationId = reservationOfQuote(quoteId);
        String prepare = pay("/api/payments/prepare", guestToken, Map.of("reservationId", reservationId, "method", "CARD"));
        pay("/api/payments/confirm", guestToken,
                Map.of("paymentId", (String) JsonPath.read(prepare, "$.data.paymentId"), "amount", 300_000));

        mockMvc.perform(auth(patch("/api/posts/" + postId + "/close"), guestToken)).andExpect(status().isBadRequest());
        mockMvc.perform(auth(patch("/api/posts/" + postId), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", "바꾸기", "category", "PENSION"))))
                .andExpect(status().isBadRequest());
    }

    // ---------- 키워드 알림 ----------

    @Test
    void 키워드와_맞는_새_요청글이_올라오면_알림이_가고_글쓴이와_안_맞는_사용자는_받지_않는다() throws Exception {
        addKeyword(otherToken, "가평 독채");   // 공백 차이가 있어도 "가평독채"와 맞는다
        addKeyword(otherToken, "펜션");        // 한 글에 키워드가 둘 맞아도 알림은 한 번
        addKeyword(hostToken, "바베큐");       // 이 글과 안 맞는 키워드

        createPost(guestToken, "가평독채 펜션 구해요", "경기 가평", "PENSION");

        assertThat(keywordNotifications(otherToken)).singleElement().asString()
                .contains("가평 독채", "펜션", "가평독채 펜션 구해요");
        assertThat(keywordNotifications(hostToken)).isEmpty();
        assertThat(keywordNotifications(guestToken)).isEmpty();
    }

    @Test
    void 글쓴이_본인의_키워드에는_알림이_가지_않는다() throws Exception {
        addKeyword(guestToken, "청주 파티룸");

        createPost(guestToken, "청주 파티룸 대관", "청주", "PARTY_ROOM");

        assertThat(keywordNotifications(guestToken)).isEmpty();
    }

    @Test
    void 지역과_카테고리_이름도_키워드_대상이다() throws Exception {
        addKeyword(otherToken, "전세버스");    // 카테고리 이름 "전세 버스"와 공백만 다름
        addKeyword(otherToken, "충주");

        createPost(guestToken, "단체 이동", "충주", "CHARTER_BUS");

        assertThat(keywordNotifications(otherToken)).singleElement().asString().contains("전세버스", "충주");
    }

    @Test
    void 키워드는_중복_짧은_값_개수_제한을_검사한다() throws Exception {
        addKeyword(otherToken, "Pension");
        // 대소문자, 공백만 다른 같은 키워드
        keywordRequest(otherToken, " pension ").andExpect(status().isConflict());
        keywordRequest(otherToken, "가").andExpect(status().isBadRequest());
        keywordRequest(otherToken, "   ").andExpect(status().isBadRequest());

        for (int i = 2; i <= 10; i++) {
            addKeyword(otherToken, "키워드" + i);
        }
        keywordRequest(otherToken, "열한번째").andExpect(status().isBadRequest());
    }

    @Test
    void 키워드_목록_조회와_삭제는_본인_것만_가능하다() throws Exception {
        long alertId = addKeyword(otherToken, "워크숍");

        String mine = mockMvc.perform(auth(get("/api/keyword-alerts"), otherToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<String>>read(mine, "$.data[*].keyword")).containsExactly("워크숍");

        mockMvc.perform(auth(delete("/api/keyword-alerts/" + alertId), guestToken)).andExpect(status().isForbidden());
        mockMvc.perform(auth(delete("/api/keyword-alerts/" + alertId), otherToken)).andExpect(status().isOk());

        // 삭제한 키워드로는 더 이상 알림이 오지 않는다
        createPost(guestToken, "워크숍 장소", "청주", "WORKSHOP");
        assertThat(keywordNotifications(otherToken)).isEmpty();
        assertThat(otherId).isPositive();
    }

    // ---------- helpers ----------

    private long hostId() throws Exception {
        return myId(hostToken);
    }

    private List<Integer> ratings(long hostId, String sort) throws Exception {
        var request = get("/api/reviews/host/" + hostId).header("Authorization", "Bearer " + guestToken);
        if (sort != null) request = request.param("sort", sort);
        String body = mockMvc.perform(request).andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        return JsonPath.read(body, "$.data[*].rating");
    }

    private long confirmedReservation(LocalDate start) throws Exception {
        String body = mockMvc.perform(auth(post("/api/reservations"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("optionId", optionId, "startDate", start.toString(),
                                "endDate", start.plusDays(1).toString(), "headcount", 4))))
                .andExpect(status().is2xxSuccessful()).andReturn().getResponse().getContentAsString();
        long reservationId = ((Number) JsonPath.read(body, "$.data.reservationId")).longValue();
        mockMvc.perform(auth(patch("/api/reservations/" + reservationId + "/confirm"), hostToken))
                .andExpect(status().isOk());
        return reservationId;
    }

    private void review(long reservationId, int rating, String content) throws Exception {
        mockMvc.perform(auth(post("/api/reviews"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("reservationId", reservationId, "rating", rating, "content", content))))
                .andExpect(status().isCreated());
    }

    private long createPost(String token, String title, String region, String category) throws Exception {
        String body = mockMvc.perform(auth(post("/api/posts"), token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", title, "content", "", "region", region, "category", category,
                                "headcount", 10, "budget", 300_000,
                                "startDate", "2027-03-01", "endDate", "2027-03-02"))))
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
        String body = mockMvc.perform(get("/api/posts/" + postId).header("Authorization", "Bearer " + guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        return JsonPath.read(body, "$.data.status");
    }

    private long addKeyword(String token, String keyword) throws Exception {
        String body = keywordRequest(token, keyword).andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.alertId")).longValue();
    }

    private org.springframework.test.web.servlet.ResultActions keywordRequest(String token, String keyword) throws Exception {
        return mockMvc.perform(auth(post("/api/keyword-alerts"), token)
                .contentType(MediaType.APPLICATION_JSON)
                .content(json(Map.of("keyword", keyword))));
    }

    private List<String> keywordNotifications(String token) throws Exception {
        entityManager.flush();
        String inbox = mockMvc.perform(auth(get("/api/notifications"), token))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        return JsonPath.read(inbox, "$.data[?(@.type=='KEYWORD_POST_MATCHED')].message");
    }

    private String pay(String path, String token, Map<String, Object> body) throws Exception {
        return mockMvc.perform(auth(post(path), token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(body)))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
    }

    private long myId(String token) throws Exception {
        String me = mockMvc.perform(auth(get("/api/users/me"), token))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(me, "$.data.userId")).longValue();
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

    private long createService(String token, String title) throws Exception {
        String body = mockMvc.perform(auth(post("/api/services"), token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", title, "description", "설명", "region", "충북 청주", "category", "PENSION"))))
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
