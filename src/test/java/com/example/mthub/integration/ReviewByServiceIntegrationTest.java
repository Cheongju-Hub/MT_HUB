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

// 호스트가 서비스를 여러 개 운영할 때 리뷰가 서비스별로 나뉘는지 — HTTP 요청부터 DB까지 실제로 통과시킨 뒤 롤백
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class ReviewByServiceIntegrationTest {

    @Autowired private MockMvc mockMvc;
    @Autowired private ObjectMapper objectMapper;
    @Autowired private EntityManager entityManager;

    private String hostToken;
    private String guestToken;
    private long hostId;
    private long serviceA;
    private long serviceB;
    private long optionA;
    private long optionB;

    @BeforeEach
    void setUp() throws Exception {
        String suffix = String.valueOf(System.nanoTime());
        hostToken = signupAndLogin("rs-host-" + suffix + "@test.com");
        guestToken = signupAndLogin("rs-guest-" + suffix + "@test.com");
        hostId = myId(hostToken);
        serviceA = createService("가평 펜션");
        serviceB = createService("청주 파티룸");
        optionA = addOption(serviceA, "객실A");
        optionB = addOption(serviceB, "룸B");
    }

    @Test
    void 서비스별_리뷰_조회는_그_서비스의_리뷰만_준다() throws Exception {
        review(optionA, 5, "A 좋아요", 10);
        review(optionA, 3, "A 보통", 20);
        review(optionB, 1, "B 별로", 30);

        String a = reviewsOfService(serviceA, null);
        String b = reviewsOfService(serviceB, null);

        assertThat(JsonPath.<List<String>>read(a, "$.data[*].content")).containsExactlyInAnyOrder("A 좋아요", "A 보통");
        assertThat(JsonPath.<List<String>>read(b, "$.data[*].content")).containsExactly("B 별로");
        assertThat(JsonPath.<List<Integer>>read(a, "$.data[*].serviceId")).containsOnly((int) serviceA);
        assertThat(JsonPath.<List<String>>read(a, "$.data[*].serviceTitle")).containsOnly("가평 펜션");
    }

    @Test
    void 호스트_리뷰_조회는_모든_서비스가_섞이고_각_리뷰에_서비스_번호가_들어있다() throws Exception {
        review(optionA, 5, "A 좋아요", 10);
        review(optionB, 1, "B 별로", 20);

        String body = mockMvc.perform(auth(get("/api/reviews/host/" + hostId), guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<List<Integer>>read(body, "$.data[?(@.content=='A 좋아요')].serviceId")).containsExactly((int) serviceA);
        assertThat(JsonPath.<List<Integer>>read(body, "$.data[?(@.content=='B 별로')].serviceId")).containsExactly((int) serviceB);
    }

    @Test
    void 서비스별_리뷰도_정렬할_수_있다() throws Exception {
        review(optionA, 3, "보통", 10);
        review(optionA, 5, "최고", 20);
        review(optionA, 1, "별로", 30);

        assertThat(ratingsOf(serviceA, "RATING_DESC")).containsExactly(5, 3, 1);
        assertThat(ratingsOf(serviceA, "RATING_ASC")).containsExactly(1, 3, 5);
        assertThat(ratingsOf(serviceA, "LATEST")).containsExactly(1, 5, 3);
        assertThat(ratingsOf(serviceA, null)).containsExactly(1, 5, 3);
        mockMvc.perform(auth(get("/api/reviews/service/" + serviceA).param("sort", "BEST"), guestToken))
                .andExpect(status().isBadRequest());
    }

    @Test
    void 리뷰가_없는_서비스는_빈_목록이고_없는_서비스는_404이다() throws Exception {
        assertThat(JsonPath.<List<Object>>read(reviewsOfService(serviceA, null), "$.data")).isEmpty();

        mockMvc.perform(auth(get("/api/reviews/service/999999"), guestToken)).andExpect(status().isNotFound());
    }

    @Test
    void 견적으로_생긴_예약의_리뷰는_서비스가_없어_서비스별_목록에_들어가지_않는다() throws Exception {
        String postBody = mockMvc.perform(auth(post("/api/posts"), guestToken).contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", "견적 요청", "content", "", "region", "청주", "category", "PENSION",
                                "headcount", 4, "budget", 300_000,
                                "startDate", LocalDate.now().plusDays(30).toString(),
                                "endDate", LocalDate.now().plusDays(31).toString()))))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        long postId = ((Number) JsonPath.read(postBody, "$.data.postId")).longValue();
        String quoteBody = mockMvc.perform(auth(post("/api/quotes"), hostToken).param("postId", String.valueOf(postId))
                        .contentType(MediaType.APPLICATION_JSON).content(json(Map.of("price", 300_000, "description", "견적"))))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        long quoteId = ((Number) JsonPath.read(quoteBody, "$.data.quoteId")).longValue();
        mockMvc.perform(auth(patch("/api/quotes/" + quoteId + "/accept"), guestToken)).andExpect(status().isOk());
        String mine = mockMvc.perform(auth(get("/api/reservations/me"), guestToken)).andReturn().getResponse().getContentAsString();
        long reservationId = ((Number) ((JSONArray) JsonPath.read(mine, "$.data[?(@.quoteId==" + quoteId + ")].reservationId")).get(0)).longValue();
        mockMvc.perform(auth(post("/api/reviews"), guestToken).contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("reservationId", reservationId, "rating", 4, "content", "견적 리뷰"))))
                .andExpect(status().isCreated());

        // 호스트 리뷰에는 보이고(서비스 번호 null), 서비스별 목록에는 없다
        String hostReviews = mockMvc.perform(auth(get("/api/reviews/host/" + hostId), guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<Object>>read(hostReviews, "$.data[?(@.content=='견적 리뷰')].serviceId")).containsExactly((Object) null);
        assertThat(JsonPath.<List<Object>>read(reviewsOfService(serviceA, null), "$.data")).isEmpty();
    }

    // ---------- helpers ----------

    private void review(long optionId, int rating, String content, int daysAhead) throws Exception {
        String reservation = mockMvc.perform(auth(post("/api/reservations"), guestToken).contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("optionId", optionId, "startDate", LocalDate.now().plusDays(daysAhead).toString(),
                                "endDate", LocalDate.now().plusDays(daysAhead + 1).toString(), "headcount", 2))))
                .andExpect(status().is2xxSuccessful()).andReturn().getResponse().getContentAsString();
        long reservationId = ((Number) JsonPath.read(reservation, "$.data.reservationId")).longValue();
        mockMvc.perform(auth(patch("/api/reservations/" + reservationId + "/confirm"), hostToken)).andExpect(status().isOk());
        mockMvc.perform(auth(post("/api/reviews"), guestToken).contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("reservationId", reservationId, "rating", rating, "content", content))))
                .andExpect(status().isCreated());
    }

    private String reviewsOfService(long serviceId, String sort) throws Exception {
        entityManager.flush();
        entityManager.clear();
        var request = auth(get("/api/reviews/service/" + serviceId), guestToken);
        if (sort != null) request = request.param("sort", sort);
        return mockMvc.perform(request).andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
    }

    private List<Integer> ratingsOf(long serviceId, String sort) throws Exception {
        return JsonPath.read(reviewsOfService(serviceId, sort), "$.data[*].rating");
    }

    private long createService(String title) throws Exception {
        String body = mockMvc.perform(auth(post("/api/services"), hostToken).contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", title, "description", "설명", "region", "충북 청주", "category", "PENSION"))))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.serviceId")).longValue();
    }

    private long addOption(long serviceId, String name) throws Exception {
        String body = mockMvc.perform(auth(post("/api/services/" + serviceId + "/options"), hostToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("name", name, "price", 100_000, "capacity", 6))))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.optionId")).longValue();
    }

    private long myId(String token) throws Exception {
        String me = mockMvc.perform(auth(get("/api/users/me"), token)).andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(me, "$.data.userId")).longValue();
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
