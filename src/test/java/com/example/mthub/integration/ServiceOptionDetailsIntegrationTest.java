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
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

// 옵션의 기준 인원/편의시설 등록과 옵션 수정(PATCH) — HTTP 요청부터 DB까지 실제로 통과시킨 뒤 롤백
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class ServiceOptionDetailsIntegrationTest {

    @Autowired private MockMvc mockMvc;
    @Autowired private ObjectMapper objectMapper;
    @Autowired private EntityManager entityManager;

    private String hostToken;
    private String guestToken;
    private String otherToken;
    private long serviceId;

    @BeforeEach
    void setUp() throws Exception {
        String suffix = String.valueOf(System.nanoTime());
        hostToken = signupAndLogin("od-host-" + suffix + "@test.com");
        guestToken = signupAndLogin("od-guest-" + suffix + "@test.com");
        otherToken = signupAndLogin("od-other-" + suffix + "@test.com");
        String service = mockMvc.perform(auth(post("/api/services"), hostToken).contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", "상세 펜션", "description", "설명", "region", "충북 청주", "category", "PENSION"))))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        serviceId = ((Number) JsonPath.read(service, "$.data.serviceId")).longValue();
    }

    // ---------- 등록 ----------

    @Test
    void 기준_인원과_편의시설을_등록하면_응답과_조회에_들어있다() throws Exception {
        String created = createOption(optionBody("큰방", 250_000, 20, 12, List.of("바비큐", "주차", "와이파이", "취사 가능")))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<Integer>read(created, "$.data.baseCapacity")).isEqualTo(12);
        assertThat(JsonPath.<Integer>read(created, "$.data.capacity")).isEqualTo(20);
        assertThat(JsonPath.<List<String>>read(created, "$.data.amenities")).containsExactly("바비큐", "주차", "와이파이", "취사 가능");

        entityManager.flush();
        entityManager.clear();
        long optionId = ((Number) JsonPath.read(created, "$.data.optionId")).longValue();
        String service = mockMvc.perform(auth(get("/api/services/" + serviceId), guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<String>>read(service, "$.data.options[0].amenities")).containsExactly("바비큐", "주차", "와이파이", "취사 가능");
        String detail = mockMvc.perform(auth(get("/api/services/" + serviceId + "/options/" + optionId), guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<Integer>read(detail, "$.data.baseCapacity")).isEqualTo(12);
        assertThat(JsonPath.<List<String>>read(detail, "$.data.amenities")).containsExactly("바비큐", "주차", "와이파이", "취사 가능");
    }

    @Test
    void 기준_인원과_편의시설은_선택이다() throws Exception {
        Map<String, Object> body = new HashMap<>(Map.of("name", "기본방", "price", 100_000, "capacity", 4));

        String created = createOption(body).andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<Object>read(created, "$.data.baseCapacity")).isNull();
        assertThat(JsonPath.<List<Object>>read(created, "$.data.amenities")).isEmpty();
    }

    @Test
    void 편의시설은_공백과_빈_값과_중복을_정리하고_순서를_유지한다() throws Exception {
        String created = createOption(optionBody("정리방", 100_000, 4, null,
                List.of("  바비큐 ", "", "주차", "   ", "바비큐", "WiFi", "wifi", "취사   가능")))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<List<String>>read(created, "$.data.amenities")).containsExactly("바비큐", "주차", "WiFi", "취사 가능");
    }

    @Test
    void 기준_인원이_최대_인원보다_크거나_편의시설_입력이_너무_길면_400이다() throws Exception {
        createOption(optionBody("잘못방", 100_000, 4, 5, List.of())).andExpect(status().isBadRequest());
        createOption(optionBody("잘못방", 100_000, 4, 0, List.of())).andExpect(status().isBadRequest());

        List<String> tooMany = new ArrayList<>();
        for (int i = 0; i < 21; i++) tooMany.add("편의시설" + i);
        createOption(optionBody("잘못방", 100_000, 4, null, tooMany)).andExpect(status().isBadRequest());
        createOption(optionBody("잘못방", 100_000, 4, null, List.of("가".repeat(31)))).andExpect(status().isBadRequest());
    }

    @Test
    void 사진과_함께_등록하는_multipart_에서도_편의시설을_받는다() throws Exception {
        MockHttpServletRequestBuilder request = multipart("/api/services/" + serviceId + "/options")
                .file(new MockMultipartFile("request", "", "application/json",
                        json(optionBody("사진방", 100_000, 4, 2, List.of("바비큐"))).getBytes(java.nio.charset.StandardCharsets.UTF_8)))
                .file(new MockMultipartFile("images", "a.png", "image/png", ("img" + System.nanoTime()).getBytes()));

        String created = mockMvc.perform(auth(request, hostToken)).andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<List<String>>read(created, "$.data.amenities")).containsExactly("바비큐");
        assertThat(JsonPath.<Integer>read(created, "$.data.baseCapacity")).isEqualTo(2);
        assertThat(JsonPath.<List<Object>>read(created, "$.data.images")).hasSize(1);
    }

    // ---------- 수정 ----------

    @Test
    void 옵션을_수정하면_모든_정보가_바뀌고_사진은_그대로_남는다() throws Exception {
        long optionId = createOptionId(optionBody("작은방", 100_000, 4, 2, List.of("주차")));
        mockMvc.perform(auth(multipart("/api/services/" + serviceId + "/options/" + optionId + "/images")
                        .file(new MockMultipartFile("images", "a.png", "image/png", ("img" + System.nanoTime()).getBytes())), hostToken))
                .andExpect(status().isCreated());

        String updated = update(hostToken, optionId, optionBody("큰방 (복층)", 250_000, 20, 12, List.of("바비큐", "와이파이")))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<String>read(updated, "$.data.name")).isEqualTo("큰방 (복층)");
        assertThat(JsonPath.<Integer>read(updated, "$.data.price")).isEqualTo(250_000);
        assertThat(JsonPath.<Integer>read(updated, "$.data.capacity")).isEqualTo(20);
        assertThat(JsonPath.<Integer>read(updated, "$.data.baseCapacity")).isEqualTo(12);
        assertThat(JsonPath.<List<String>>read(updated, "$.data.amenities")).containsExactly("바비큐", "와이파이");
        assertThat(JsonPath.<List<Object>>read(updated, "$.data.images")).hasSize(1);

        // 편의시설을 비우고 기준 인원을 없앨 수도 있다
        String cleared = update(hostToken, optionId, optionBody("큰방 (복층)", 250_000, 20, null, List.of()))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<Object>read(cleared, "$.data.baseCapacity")).isNull();
        assertThat(JsonPath.<List<Object>>read(cleared, "$.data.amenities")).isEmpty();
    }

    @Test
    void 내_옵션이_아니거나_없는_옵션은_수정할_수_없다() throws Exception {
        long optionId = createOptionId(optionBody("작은방", 100_000, 4, null, List.of()));

        update(otherToken, optionId, optionBody("바꿈", 100_000, 4, null, List.of())).andExpect(status().isForbidden());
        update(hostToken, 999_999, optionBody("바꿈", 100_000, 4, null, List.of())).andExpect(status().isNotFound());
        update(hostToken, optionId, optionBody("바꿈", 100_000, 4, 9, List.of())).andExpect(status().isBadRequest());
    }

    @Test
    void 끝나지_않은_예약이_있으면_가격은_바꿀_수_없고_다른_정보는_바꿀_수_있다() throws Exception {
        long optionId = createOptionId(optionBody("예약방", 100_000, 10, null, List.of()));
        reserve(optionId, LocalDate.now().plusDays(20), 6);

        // 가격 변경 거절
        update(hostToken, optionId, optionBody("예약방", 150_000, 10, null, List.of())).andExpect(status().isConflict());
        // 이름, 편의시설, 최대 인원 늘리기는 가능
        String updated = update(hostToken, optionId, optionBody("예약방 (리뉴얼)", 100_000, 12, 8, List.of("바비큐")))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<String>read(updated, "$.data.name")).isEqualTo("예약방 (리뉴얼)");
        assertThat(JsonPath.<Integer>read(updated, "$.data.capacity")).isEqualTo(12);
        // 이미 예약된 인원(6명)보다 작게 줄이는 것은 거절
        update(hostToken, optionId, optionBody("예약방 (리뉴얼)", 100_000, 5, null, List.of())).andExpect(status().isConflict());
    }

    @Test
    void 취소되었거나_이미_끝난_예약은_가격_변경을_막지_않는다() throws Exception {
        long optionId = createOptionId(optionBody("지난방", 100_000, 10, null, List.of()));
        long cancelled = reserve(optionId, LocalDate.now().plusDays(20), 4);
        mockMvc.perform(auth(patch("/api/reservations/" + cancelled + "/cancel"), guestToken)).andExpect(status().isOk());
        reserve(optionId, LocalDate.now().minusDays(10), 4); // 이미 끝난 예약

        update(hostToken, optionId, optionBody("지난방", 150_000, 10, null, List.of())).andExpect(status().isOk());
    }

    // ---------- helpers ----------

    private long reserve(long optionId, LocalDate start, int headcount) throws Exception {
        String body = mockMvc.perform(auth(post("/api/reservations"), guestToken).contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("optionId", optionId, "startDate", start.toString(),
                                "endDate", start.plusDays(1).toString(), "headcount", headcount))))
                .andExpect(status().is2xxSuccessful()).andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.reservationId")).longValue();
    }

    private Map<String, Object> optionBody(String name, int price, int capacity, Integer baseCapacity, List<String> amenities) {
        Map<String, Object> body = new HashMap<>();
        body.put("name", name);
        body.put("description", "설명");
        body.put("price", price);
        body.put("capacity", capacity);
        if (baseCapacity != null) body.put("baseCapacity", baseCapacity);
        body.put("amenities", amenities);
        return body;
    }

    private ResultActions createOption(Map<String, Object> body) throws Exception {
        return mockMvc.perform(auth(post("/api/services/" + serviceId + "/options"), hostToken)
                .contentType(MediaType.APPLICATION_JSON).content(json(body)));
    }

    private long createOptionId(Map<String, Object> body) throws Exception {
        String created = createOption(body).andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(created, "$.data.optionId")).longValue();
    }

    private ResultActions update(String token, long optionId, Map<String, Object> body) throws Exception {
        return mockMvc.perform(auth(patch("/api/services/" + serviceId + "/options/" + optionId), token)
                .contentType(MediaType.APPLICATION_JSON).content(json(body)));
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
