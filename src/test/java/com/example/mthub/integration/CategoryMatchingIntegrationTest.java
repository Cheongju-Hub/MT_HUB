package com.example.mthub.integration;

import com.example.mthub.matching.dto.ParsedCriteria;
import com.example.mthub.matching.service.OpenAiMatchParser;
import com.example.mthub.post.entity.CategoryGroup;
import com.example.mthub.post.entity.PostCategory;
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
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.BDDMockito.given;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

// ✅ HTTP 요청부터 DB까지 실제 스택(보안 필터, 컨트롤러, 서비스, JPA, Flyway 스키마)을 통과시키는 통합 테스트
// OpenAI 호출만 목업으로 대체 — 키 없이도 새 카테고리/가격 기준/날짜 필터 흐름을 검증하고, 테스트 후 롤백
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class CategoryMatchingIntegrationTest {

    @Autowired private MockMvc mockMvc;
    @Autowired private ObjectMapper objectMapper;
    @Autowired private EntityManager entityManager;
    @MockitoBean private OpenAiMatchParser openAiMatchParser;

    private static final LocalDate START = LocalDate.of(2026, 12, 20);
    private static final LocalDate END = LocalDate.of(2026, 12, 22);

    private String hostToken;
    private String guestToken;
    private long pensionId;
    private long pensionOptionId;
    private long busId;

    @BeforeEach
    void setUp() throws Exception {
        String suffix = String.valueOf(System.nanoTime());
        hostToken = signupAndLogin("it-host-" + suffix + "@test.com");
        guestToken = signupAndLogin("it-guest-" + suffix + "@test.com");

        // 펜션: 객실 20만원/1박, 10명 수용 / 전세 버스: 1대 50만원/1일, 45명 수용
        pensionId = createService("IT 펜션", "PENSION");
        pensionOptionId = addOption(pensionId, "객실A", 200_000, 10);
        busId = createService("IT 전세버스", "CHARTER_BUS");
        addOption(busId, "45인승", 500_000, 45);
    }

    // 한 테스트가 하나의 트랜잭션이라 영속성 컨텍스트 캐시에 옵션이 비어 있는 서비스가 남음 — 실제 요청처럼 DB에서 다시 읽게 비움
    private void flushAndClear() {
        entityManager.flush();
        entityManager.clear();
    }

    @Test
    void 알_수_없는_카테고리_값은_모든_입력_경로에서_거부된다() throws Exception {
        mockMvc.perform(auth(post("/api/services"), hostToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", "x", "category", "NO_SUCH_CATEGORY"))))
                .andExpect(status().isBadRequest());
        mockMvc.perform(auth(post("/api/posts"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", "x", "content", "y", "category", "NO_SUCH_CATEGORY"))))
                .andExpect(status().isBadRequest());
        mockMvc.perform(auth(put("/api/post-drafts/me"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", "x", "category", "NO_SUCH_CATEGORY"))))
                .andExpect(status().isBadRequest());
    }

    // 옛 값을 보내면 조용히 넘어가지 않고 400 + 사용 가능한 값을 알려줘야 클라이언트가 계약 불일치를 바로 알 수 있음
    @Test
    void 옛_카테고리_값은_거부되고_사용_가능한_값을_알려준다() throws Exception {
        for (String oldValue : List.of("ACCOMMODATION", "BUS", "EQUIPMENT", "CATERING", "ETC")) {
            String body = mockMvc.perform(auth(post("/api/posts"), guestToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json(Map.of("title", "x", "content", "y", "category", oldValue))))
                    .andExpect(status().isBadRequest())
                    .andReturn().getResponse().getContentAsString();
            String message = JsonPath.read(body, "$.message");
            assertThat(message).contains("category", oldValue, "PENSION", "CHARTER_BUS", "RESTAURANT", "WORKSHOP", "PARTY_ROOM");
        }
    }

    // 다른 계정이 목록을 조회했을 때 글이 보여야 함 (배포 환경에서 보고된 증상 재현)
    @Test
    void 다른_계정에서도_등록한_견적_요청_글이_목록에_보인다() throws Exception {
        String post = mockMvc.perform(auth(post("/api/posts"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", "공개 글 확인", "content", "내용", "category", "PENSION"))))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        int postId = JsonPath.read(post, "$.data.postId");

        String otherToken = signupAndLogin("it-other-" + System.nanoTime() + "@test.com");
        String list = mockMvc.perform(auth(get("/api/posts"), otherToken))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();

        assertThat(JsonPath.<List<Integer>>read(list, "$.data[*].postId")).contains(postId);
    }

    @Test
    void 새_카테고리로_서비스_게시글_임시저장을_만들_수_있다() throws Exception {
        for (PostCategory category : PostCategory.values()) {
            createService("IT " + category, category.name());
            mockMvc.perform(auth(post("/api/posts"), guestToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json(Map.of("title", "견적 " + category, "content", "내용", "category", category.name()))))
                    .andExpect(status().is2xxSuccessful());
        }
        mockMvc.perform(auth(put("/api/post-drafts/me"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", "임시", "category", "WORKSHOP"))))
                .andExpect(status().is2xxSuccessful());
    }

    @Test
    void 인증_없이는_추천_검색을_할_수_없다() throws Exception {
        mockMvc.perform(post("/api/matching/search")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("query", "가평 펜션"))))
                .andExpect(status().is4xxClientError());
    }

    @Test
    void 카테고리를_지정한_검색은_해당_카테고리만_돌려주고_예상_총액을_계산한다() throws Exception {
        given(openAiMatchParser.parse(any())).willReturn(criteria(PostCategory.PENSION, null, START, END, 20));

        String body = search();

        List<Integer> ids = JsonPath.read(body, "$.data.results[*].serviceId");
        assertThat(ids).contains((int) pensionId).doesNotContain((int) busId);
        // 객실 20만원 x 2박 x 객실 2개(20명 / 10명) = 80만원, 1인당 4만원
        assertThat(intAt(body, pensionId, "estimatedTotal")).isEqualTo(800_000);
        assertThat(intAt(body, pensionId, "estimatedPerPerson")).isEqualTo(40_000);
        assertThat(JsonPath.<List<String>>read(body, "$.data.results[?(@.serviceId==" + pensionId + ")].priceBasis"))
                .containsExactly("PER_ROOM_PER_NIGHT");
        assertThat(JsonPath.<String>read(body, "$.data.parsedCriteria.category")).isEqualTo("PENSION");
    }

    @Test
    void 숙박_그룹으로_검색하면_숙박_카테고리만_나오고_전세버스는_제외된다() throws Exception {
        given(openAiMatchParser.parse(any())).willReturn(criteria(null, CategoryGroup.LODGING, START, END, 10));

        List<Integer> ids = JsonPath.read(search(), "$.data.results[*].serviceId");

        assertThat(ids).contains((int) pensionId).doesNotContain((int) busId);
    }

    @Test
    void 카테고리를_지정하지_않으면_모든_카테고리가_후보가_된다() throws Exception {
        given(openAiMatchParser.parse(any())).willReturn(criteria(null, null, null, null, 10));

        List<Integer> ids = JsonPath.read(search(), "$.data.results[*].serviceId");

        assertThat(ids).contains((int) pensionId, (int) busId);
    }

    @Test
    void 예약이_겹치는_기간에는_서비스가_빠지고_퇴실일에는_다시_나온다() throws Exception {
        // 게스트가 12/20~12/22 예약 (대기 상태) -> 객실A는 12/20, 12/21 밤 점유
        mockMvc.perform(auth(post("/api/reservations"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("optionId", pensionOptionId,
                                "startDate", START.toString(), "endDate", END.toString(), "headcount", 10))))
                .andExpect(status().is2xxSuccessful());

        // 겹치는 기간 -> 제외
        given(openAiMatchParser.parse(any())).willReturn(criteria(PostCategory.PENSION, null, START.plusDays(1), END.plusDays(1), 10));
        assertThat(JsonPath.<List<Integer>>read(search(), "$.data.results[*].serviceId")).doesNotContain((int) pensionId);

        // 퇴실일(12/22) 입실 -> 이용 가능
        given(openAiMatchParser.parse(any())).willReturn(criteria(PostCategory.PENSION, null, END, END.plusDays(1), 10));
        assertThat(JsonPath.<List<Integer>>read(search(), "$.data.results[*].serviceId")).contains((int) pensionId);

        // 날짜를 말하지 않으면 필터 없음
        given(openAiMatchParser.parse(any())).willReturn(criteria(PostCategory.PENSION, null, null, null, 10));
        assertThat(JsonPath.<List<Integer>>read(search(), "$.data.results[*].serviceId")).contains((int) pensionId);
    }

    @Test
    void 호스트에게_관심_알림을_보내면_호스트_알림함에_쌓인다() throws Exception {
        given(openAiMatchParser.parse(any())).willReturn(criteria(PostCategory.PENSION, null, START, END, 10));
        int matchRequestId = JsonPath.read(search(), "$.data.matchRequestId");

        mockMvc.perform(auth(post("/api/matching/" + matchRequestId + "/notify"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("serviceIds", List.of(pensionId)))))
                .andExpect(status().isOk());

        String inbox = mockMvc.perform(auth(get("/api/notifications"), hostToken))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<String>>read(inbox, "$.data[*].type")).contains("HOST_INTEREST_RECEIVED");
    }

    // ---------- helpers ----------

    private ParsedCriteria criteria(PostCategory category, CategoryGroup group, LocalDate start, LocalDate end, int headcount) {
        return new ParsedCriteria("경기", start, end, headcount, null, 5_000_000, category, group, List.of());
    }

    private String search() throws Exception {
        flushAndClear();
        return mockMvc.perform(auth(post("/api/matching/search"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("query", "아무 문장"))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
    }

    private int intAt(String body, long serviceId, String field) {
        List<Integer> values = JsonPath.read(body, "$.data.results[?(@.serviceId==" + serviceId + ")]." + field);
        return values.get(0);
    }

    private String signupAndLogin(String email) throws Exception {
        mockMvc.perform(post("/api/users/signup")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("email", email, "password", "password123", "name", "통합테스트"))))
                .andExpect(status().is2xxSuccessful());
        String login = mockMvc.perform(post("/api/users/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("email", email, "password", "password123"))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        return JsonPath.read(login, "$.data.token");
    }

    private long createService(String title, String category) throws Exception {
        String body = mockMvc.perform(auth(post("/api/services"), hostToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", title, "description", "설명", "region", "경기 가평", "category", category))))
                .andExpect(status().is2xxSuccessful())
                .andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.serviceId")).longValue();
    }

    private long addOption(long serviceId, String name, int price, int capacity) throws Exception {
        String body = mockMvc.perform(auth(post("/api/services/" + serviceId + "/options"), hostToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("name", name, "price", price, "capacity", capacity))))
                .andExpect(status().is2xxSuccessful())
                .andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.optionId")).longValue();
    }

    private MockHttpServletRequestBuilder auth(MockHttpServletRequestBuilder builder, String token) {
        return builder.header("Authorization", "Bearer " + token);
    }

    private String json(Object value) throws Exception {
        return objectMapper.writeValueAsString(value);
    }
}
