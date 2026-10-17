package com.example.mthub.integration;

import com.example.mthub.matching.dto.ParsedCriteria;
import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.matching.service.AiPickRateLimiter;
import com.example.mthub.matching.service.OpenAiMatchParser;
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
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

// ✅ 프론트 개편분(docs/backend_todo.md)과 맞춘 API 통합 테스트 — 결제, AI 픽, 알림, 시세, 예약 응답
// OpenAI 호출만 목업으로 대체하고 나머지는 HTTP 요청부터 DB까지 실제로 통과시킨 뒤 롤백
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class FrontendIntegrationTest {

    @Autowired private MockMvc mockMvc;
    @Autowired private ObjectMapper objectMapper;
    @Autowired private EntityManager entityManager;
    @MockitoBean private OpenAiMatchParser openAiMatchParser;
    @MockitoBean private AiPickRateLimiter rateLimiter;

    private static final LocalDate START = LocalDate.of(2026, 12, 20);
    private static final LocalDate END = LocalDate.of(2026, 12, 21);

    private String hostToken;
    private long hostId;
    private String guestToken;
    private long guestId;
    private long pensionId;
    private long pensionOptionId;

    @BeforeEach
    void setUp() throws Exception {
        String suffix = String.valueOf(System.nanoTime());
        hostToken = signupAndLogin("fe-host-" + suffix + "@test.com");
        hostId = myId(hostToken);
        guestToken = signupAndLogin("fe-guest-" + suffix + "@test.com");
        guestId = myId(guestToken);

        pensionId = createService(hostToken, "FE 펜션", "PENSION", "충북 청주");
        pensionOptionId = addOption(pensionId, "객실A", 200_000, 10);
        given(openAiMatchParser.isAvailable()).willReturn(false);
        given(rateLimiter.tryAcquire(any())).willReturn(true);
    }

    // ---------- 결제 ----------

    @Test
    void 결제_준비는_서버가_금액을_확정하고_승인하면_예약이_결제완료_확정이_된다() throws Exception {
        long reservationId = reserve(guestToken);

        // 화면이 틀린 금액을 보내도 서버가 예약 금액(옵션 가격)으로 확정한다
        String prepare = pay("/api/payments/prepare", guestToken,
                Map.of("reservationId", reservationId, "method", "CARD", "amount", 1,
                        "cardCompany", "신한", "installment", 0));
        String paymentId = JsonPath.read(prepare, "$.data.paymentId");
        assertThat(JsonPath.<Integer>read(prepare, "$.data.amount")).isEqualTo(200_000);
        assertThat(JsonPath.<String>read(prepare, "$.data.orderName")).contains("FE 펜션", "객실A");
        assertThat(JsonPath.<Object>read(prepare, "$.data.pgProvider")).isNull();

        String confirm = pay("/api/payments/confirm", guestToken,
                Map.of("paymentId", paymentId, "amount", 200_000));
        assertThat(JsonPath.<String>read(confirm, "$.data.method")).isEqualTo("CARD");
        assertThat(JsonPath.<String>read(confirm, "$.data.methodDetail")).isEqualTo("신한카드 · 일시불");
        assertThat(((Number) JsonPath.read(confirm, "$.data.reservationId")).longValue()).isEqualTo(reservationId);
        assertThat(JsonPath.<String>read(confirm, "$.data.approvedAt")).isNotBlank();

        // 예약 목록에 결제완료/확정으로 반영
        entityManager.flush();
        entityManager.clear();
        String mine = mockMvc.perform(auth(get("/api/reservations/me"), guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<String>>read(mine, "$.data[?(@.reservationId==" + reservationId + ")].paymentStatus"))
                .containsExactly("PAID");
        assertThat(JsonPath.<List<String>>read(mine, "$.data[?(@.reservationId==" + reservationId + ")].reservationStatus"))
                .containsExactly("CONFIRMED");

        // 호스트에게 결제 완료 알림
        String inbox = mockMvc.perform(auth(get("/api/notifications"), hostToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<String>>read(inbox, "$.data[*].type")).contains("RESERVATION_CONFIRMED");
    }

    @Test
    void 같은_주문의_승인_요청이_다시_오면_이미_승인된_결과를_그대로_돌려준다() throws Exception {
        long reservationId = reserve(guestToken);
        String paymentId = prepareFor(reservationId, "KAKAOPAY");

        String first = pay("/api/payments/confirm", guestToken, Map.of("paymentId", paymentId, "amount", 200_000));
        String second = pay("/api/payments/confirm", guestToken, Map.of("paymentId", paymentId, "amount", 200_000));

        assertThat(JsonPath.<String>read(second, "$.data.approvedAt")).isEqualTo(JsonPath.read(first, "$.data.approvedAt"));
        assertThat(JsonPath.<String>read(second, "$.data.methodDetail")).isEqualTo("카카오페이");
    }

    @Test
    void 결제수단만_바꿔_다시_준비하면_같은_주문을_재사용한다() throws Exception {
        long reservationId = reserve(guestToken);

        String first = prepareFor(reservationId, "CARD");
        String second = prepareFor(reservationId, "TOSSPAY");

        assertThat(second).isEqualTo(first);
    }

    @Test
    void 금액이_다르면_승인을_거부한다() throws Exception {
        long reservationId = reserve(guestToken);
        String paymentId = prepareFor(reservationId, "CARD");

        String body = mockMvc.perform(auth(post("/api/payments/confirm"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("paymentId", paymentId, "amount", 100))))
                .andExpect(status().isBadRequest())
                .andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<String>read(body, "$.message")).contains("결제 금액");
    }

    @Test
    void 남의_예약은_결제할_수_없다() throws Exception {
        long reservationId = reserve(guestToken);

        mockMvc.perform(auth(post("/api/payments/prepare"), hostToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("reservationId", reservationId, "method", "CARD"))))
                .andExpect(status().isForbidden());
    }

    @Test
    void 이미_결제된_예약과_취소된_예약은_결제_준비를_거부한다() throws Exception {
        long paid = reserve(guestToken);
        String paymentId = prepareFor(paid, "CARD");
        pay("/api/payments/confirm", guestToken, Map.of("paymentId", paymentId, "amount", 200_000));
        mockMvc.perform(auth(post("/api/payments/prepare"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("reservationId", paid, "method", "CARD"))))
                .andExpect(status().isConflict());

        long cancelled = reserve(guestToken);
        mockMvc.perform(auth(patch("/api/reservations/" + cancelled + "/cancel"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("reason", "테스트"))))
                .andExpect(status().is2xxSuccessful());
        mockMvc.perform(auth(post("/api/payments/prepare"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("reservationId", cancelled, "method", "CARD"))))
                .andExpect(status().isBadRequest());
    }

    @Test
    void 없는_결제_주문번호와_잘못된_결제수단은_거부한다() throws Exception {
        mockMvc.perform(auth(post("/api/payments/confirm"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("paymentId", "pay_none", "amount", 1))))
                .andExpect(status().isNotFound());
        mockMvc.perform(auth(post("/api/payments/prepare"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("reservationId", 1, "method", "BITCOIN"))))
                .andExpect(status().isBadRequest());
    }

    // ---------- AI 픽 ----------

    @Test
    void AI_픽_매칭은_키가_없으면_요청서_입력값으로_추천하고_프론트_형식으로_돌려준다() throws Exception {
        // 펜션 20명 1박, 예산 100만원(1박 총액) — 객실 20만원 x 2개 = 40만원이라 예산 이내
        Map<String, Object> body = Map.of(
                "query", "대전 근처 20명 1박",
                "category", "PENSION",
                "conditions", Map.of("date", START.toString(), "nights", "1박", "people", 20,
                        "budget", 100, "region", "청주·충북 근교", "bbq", true));

        String res = aiPick("/api/ai-pick/matches", guestToken, body);

        List<Integer> ids = JsonPath.read(res, "$.data[*].serviceId");
        assertThat(ids).contains((int) pensionId);
        String filter = "$.data[?(@.serviceId==" + pensionId + ")]";
        assertThat(JsonPath.<List<String>>read(res, filter + ".category")).containsExactly("PENSION");
        assertThat(JsonPath.<List<String>>read(res, filter + ".priceUnit")).containsExactly("1박");
        assertThat(JsonPath.<List<Integer>>read(res, filter + ".minPrice")).containsExactly(200_000);
        double score = ((Number) JsonPath.<List<Object>>read(res, filter + ".score").get(0)).doubleValue();
        assertThat(score).isBetween(0.0, 1.0);
        assertThat(JsonPath.<List<Object>>read(res, filter + ".reviewCount")).hasSize(1);
    }

    @Test
    void AI_픽_매칭은_지정한_카테고리만_돌려주고_최대_12개다() throws Exception {
        long bus = createService(hostToken, "FE 전세버스", "CHARTER_BUS", "충북 청주");
        addOption(bus, "45인승", 500_000, 45);
        entityManager.flush();
        entityManager.clear();

        String res = aiPick("/api/ai-pick/matches", guestToken,
                Map.of("query", "버스", "category", "CHARTER_BUS", "conditions", Map.of()));

        List<String> categories = JsonPath.read(res, "$.data[*].category");
        assertThat(categories).isNotEmpty().allMatch("CHARTER_BUS"::equals);
        assertThat(categories.size()).isLessThanOrEqualTo(12);
    }

    @Test
    void AI_픽_매칭은_키가_있으면_GPT_결과를_쓰고_사용자가_고른_카테고리가_우선한다() throws Exception {
        given(openAiMatchParser.isAvailable()).willReturn(true);
        given(openAiMatchParser.parse(any())).willReturn(
                new ParsedCriteria("충북", START, END, 10, null, 5_000_000, PostCategory.RESTAURANT, null, List.of()));

        String res = aiPick("/api/ai-pick/matches", guestToken,
                Map.of("query", "청주 모임", "category", "PENSION", "conditions", Map.of()));

        List<Integer> ids = JsonPath.read(res, "$.data[*].serviceId");
        assertThat(ids).contains((int) pensionId);
    }

    // "가평 펜션"으로 찾았는데 청주 펜션이 나오던 문제 + 서비스별 일치 키워드 표시
    @Test
    void AI_픽은_지정한_지역의_서비스만_돌려주고_일치율과_일치_키워드를_함께_준다() throws Exception {
        long gapyeong = createService(hostToken, "FE 가평 펜션", "PENSION", "경기 가평군");
        addOption(gapyeong, "독채", 250_000, 20);
        given(openAiMatchParser.isAvailable()).willReturn(true);
        given(openAiMatchParser.parse(any())).willReturn(new ParsedCriteria(
                "가평", null, null, 20, null, 1_000_000, PostCategory.PENSION, null, List.of("바비큐", "수영장")));

        String res = aiPick("/api/ai-pick/matches", guestToken,
                Map.of("query", "가평 펜션 20명 바비큐 수영장", "conditions", Map.of()));

        List<Integer> ids = JsonPath.read(res, "$.data[*].serviceId");
        assertThat(ids).contains((int) gapyeong).doesNotContain((int) pensionId); // 충북 청주 펜션은 제외
        String card = "$.data[?(@.serviceId==" + gapyeong + ")]";
        // 유형, 지역, 인원, 예산은 맞고 시설(바비큐, 수영장) 소개글이 없어서 둘 다 빠짐: 4/6 = 67%
        assertThat(JsonPath.<List<Integer>>read(res, card + ".matchPercent")).containsExactly(67);
        assertThat(JsonPath.<List<List<String>>>read(res, card + ".matchedKeywords").get(0))
                .containsExactly("펜션", "가평", "20명 수용", "예산 이내");
        assertThat(JsonPath.<List<List<String>>>read(res, card + ".missedKeywords").get(0))
                .containsExactly("바비큐", "수영장");
    }

    @Test
    void AI_픽_지역이나_날짜를_만족하지_못하면_근처_표현이_있어도_무조건_제외한다() throws Exception {
        long gapyeong = createService(hostToken, "FE 가평 펜션", "PENSION", "경기 가평군");
        long gapyeongOption = addOption(gapyeong, "독채", 250_000, 20);
        given(openAiMatchParser.isAvailable()).willReturn(true);

        // 지역: "가평 근처"라고 해도 가평이 아닌 서비스(충북 청주 펜션)는 제외
        given(openAiMatchParser.parse(any())).willReturn(new ParsedCriteria(
                "가평", null, null, null, null, null, PostCategory.PENSION, null, List.of()));
        String byRegion = aiPick("/api/ai-pick/matches", guestToken,
                Map.of("query", "가평 근처 펜션", "conditions", Map.of()));
        List<Integer> regionIds = JsonPath.read(byRegion, "$.data[*].serviceId");
        assertThat(regionIds).contains((int) gapyeong).doesNotContain((int) pensionId);

        // 날짜: 지역이 맞아도 그 기간에 예약이 차 있으면 제외
        mockMvc.perform(auth(post("/api/reservations"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("optionId", gapyeongOption, "startDate", START.toString(),
                                "endDate", END.toString(), "headcount", 10))))
                .andExpect(status().is2xxSuccessful());
        given(openAiMatchParser.parse(any())).willReturn(new ParsedCriteria(
                "가평", START, END, 10, null, null, PostCategory.PENSION, null, List.of()));
        String byDate = aiPick("/api/ai-pick/matches", guestToken,
                Map.of("query", "가평 펜션 12월 20일", "conditions", Map.of()));
        List<Integer> dateIds = JsonPath.read(byDate, "$.data[*].serviceId");
        assertThat(dateIds).doesNotContain((int) gapyeong);
    }

    @Test
    void AI_픽_GPT_호출_한도를_넘으면_오류_없이_요청서_입력값으로_추천한다() throws Exception {
        given(openAiMatchParser.isAvailable()).willReturn(true);
        given(rateLimiter.tryAcquire(any())).willReturn(false);

        String res = aiPick("/api/ai-pick/matches", guestToken,
                Map.of("query", "청주 펜션", "category", "PENSION", "conditions", Map.of("people", 10)));

        assertThat(JsonPath.<List<Integer>>read(res, "$.data[*].serviceId")).contains((int) pensionId);
        verify(openAiMatchParser, never()).parse(any());
    }

    @Test
    void AI_픽_GPT_분석이_실패해도_요청서_입력값으로_추천한다() throws Exception {
        given(openAiMatchParser.isAvailable()).willReturn(true);
        given(openAiMatchParser.parse(any())).willThrow(new CustomException(ErrorCode.MATCH_PARSE_FAILED));

        String res = aiPick("/api/ai-pick/matches", guestToken,
                Map.of("query", "청주 펜션", "category", "PENSION", "conditions", Map.of("people", 10)));

        assertThat(JsonPath.<List<Integer>>read(res, "$.data[*].serviceId")).contains((int) pensionId);
    }

    @Test
    void 매칭_검색은_GPT_호출_한도를_넘으면_429로_거부한다() throws Exception {
        given(rateLimiter.tryAcquire(any())).willReturn(false);

        mockMvc.perform(auth(post("/api/matching/search"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("query", "청주 펜션 20명"))))
                .andExpect(status().isTooManyRequests());
        verify(openAiMatchParser, never()).parse(any());
    }

    @Test
    void AI_픽_매칭에_옛_카테고리_값을_보내면_허용_값을_알려주며_거부한다() throws Exception {
        String body = mockMvc.perform(auth(post("/api/ai-pick/matches"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("query", "x", "category", "ACCOMMODATION"))))
                .andExpect(status().isBadRequest())
                .andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<String>read(body, "$.message")).contains("category", "PENSION");
    }

    @Test
    void AI_픽_알림은_호스트마다_한_번만_보내고_호스트_알림함에_쌓인다() throws Exception {
        long second = createService(hostToken, "FE 펜션 2호점", "PENSION", "충북 청주");
        addOption(second, "객실B", 150_000, 8);

        String res = aiPick("/api/ai-pick/notifications", guestToken,
                Map.of("query", "청주 20명", "category", "PENSION", "serviceIds", List.of(pensionId, second)));

        // 같은 호스트의 서비스 2개를 골랐어도 알림은 1건
        assertThat(JsonPath.<Integer>read(res, "$.data.sentCount")).isEqualTo(1);
        String inbox = mockMvc.perform(auth(get("/api/notifications"), hostToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<String>>read(inbox, "$.data[?(@.type=='AI_PICK_REQUEST')].message")).hasSize(1);
    }

    @Test
    void AI_픽_알림은_내_서비스에는_보내지_않고_없는_서비스뿐이면_404다() throws Exception {
        // 호스트가 자기 서비스에 보내면 0건
        String own = aiPick("/api/ai-pick/notifications", hostToken,
                Map.of("serviceIds", List.of(pensionId)));
        assertThat(JsonPath.<Integer>read(own, "$.data.sentCount")).isEqualTo(0);

        mockMvc.perform(auth(post("/api/ai-pick/notifications"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("serviceIds", List.of(999_999_999)))))
                .andExpect(status().isNotFound());
        mockMvc.perform(auth(post("/api/ai-pick/notifications"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("serviceIds", List.of()))))
                .andExpect(status().isBadRequest());
    }

    // ---------- 예약 응답, 시세 ----------

    @Test
    void 견적_수락으로_생긴_예약_응답에는_quoteId와_postId가_들어간다() throws Exception {
        String postBody = mockMvc.perform(auth(post("/api/posts"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", "FE 요청", "content", "내용", "category", "PENSION"))))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        long postId = ((Number) JsonPath.read(postBody, "$.data.postId")).longValue();

        String quoteBody = mockMvc.perform(auth(post("/api/quotes?postId=" + postId), hostToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("price", 500_000, "description", "제안"))))
                .andExpect(status().is2xxSuccessful()).andReturn().getResponse().getContentAsString();
        long quoteId = ((Number) JsonPath.read(quoteBody, "$.data.quoteId")).longValue();

        mockMvc.perform(auth(patch("/api/quotes/" + quoteId + "/accept"), guestToken))
                .andExpect(status().isOk());
        entityManager.flush();
        entityManager.clear();

        String mine = mockMvc.perform(auth(get("/api/reservations/me"), guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<Integer>>read(mine, "$.data[?(@.quoteId==" + quoteId + ")].postId"))
                .containsExactly((int) postId);

        // 즉시 예약은 quoteId, postId 가 null
        long instant = reserve(guestToken);
        entityManager.flush();
        entityManager.clear();
        String again = mockMvc.perform(auth(get("/api/reservations/me"), guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<Object>>read(again, "$.data[?(@.reservationId==" + instant + ")].postId")).containsNull();
    }

    // 화면에서 "상세 내용"은 선택 입력인데 서버가 필수로 막아, 상세 내용을 안 쓴 요청 글이 저장되지 않던 문제의 회귀 테스트
    @Test
    void 상세_내용_없이도_견적_요청_글을_등록하고_수정할_수_있다() throws Exception {
        String created = mockMvc.perform(auth(post("/api/posts"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", "내용 없는 요청", "content", "", "region", "충북", "headcount", 10,
                                "budget", 0, "category", "PENSION"))))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        long postId = ((Number) JsonPath.read(created, "$.data.postId")).longValue();

        // 내용 필드를 아예 보내지 않아도 된다
        mockMvc.perform(auth(post("/api/posts"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", "내용 필드 없음", "category", "WORKSHOP"))))
                .andExpect(status().isCreated());
        mockMvc.perform(auth(patch("/api/posts/" + postId), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", "수정한 요청", "content", ""))))
                .andExpect(status().isOk());
        // 제목은 여전히 필수
        mockMvc.perform(auth(post("/api/posts"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", "", "content", "내용"))))
                .andExpect(status().isBadRequest());
    }

    // 호스트 예약 목록 쿼리가 option/quote 를 INNER JOIN 해서 항상 빈 목록이던 버그의 회귀 테스트
    @Test
    void 호스트_예약_목록에는_즉시_예약과_견적_수락_예약이_모두_보이고_다른_호스트에게는_안_보인다() throws Exception {
        long instant = reserve(guestToken);

        String postBody = mockMvc.perform(auth(post("/api/posts"), guestToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", "FE 호스트 예약", "content", "내용", "category", "PENSION"))))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        long postId = ((Number) JsonPath.read(postBody, "$.data.postId")).longValue();
        String quoteBody = mockMvc.perform(auth(post("/api/quotes?postId=" + postId), hostToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("price", 400_000, "description", "제안"))))
                .andExpect(status().is2xxSuccessful()).andReturn().getResponse().getContentAsString();
        long quoteId = ((Number) JsonPath.read(quoteBody, "$.data.quoteId")).longValue();
        mockMvc.perform(auth(patch("/api/quotes/" + quoteId + "/accept"), guestToken)).andExpect(status().isOk());
        entityManager.flush();
        entityManager.clear();

        String hostList = mockMvc.perform(auth(get("/api/reservations/host/me"), hostToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<Integer>>read(hostList, "$.data[*].reservationId")).contains((int) instant);
        assertThat(JsonPath.<List<Integer>>read(hostList, "$.data[*].quoteId")).contains((int) quoteId);

        // 게스트(호스트가 아님)에게는 호스트 예약 목록이 비어 있다
        String guestList = mockMvc.perform(auth(get("/api/reservations/host/me"), guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<List<Object>>read(guestList, "$.data")).isEmpty();
    }

    @Test
    void 시세_API는_카테고리별_최저_평균_최고와_기준_문구를_돌려준다() throws Exception {
        long party = createService(hostToken, "FE 파티룸", "PARTY_ROOM", "충북 청주");
        addOption(party, "소형", 100_000, 10);
        addOption(party, "대형", 300_000, 30);
        entityManager.flush();
        entityManager.clear();

        String res = mockMvc.perform(auth(get("/api/stats/prices?category=PARTY_ROOM"), guestToken))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();

        int min = JsonPath.read(res, "$.data.min");
        int avg = JsonPath.read(res, "$.data.avg");
        int max = JsonPath.read(res, "$.data.max");
        assertThat(min).isLessThanOrEqualTo(100_000);
        assertThat(max).isGreaterThanOrEqualTo(300_000);
        assertThat(avg).isBetween(min, max);
        assertThat(((Number) JsonPath.read(res, "$.data.count")).longValue()).isGreaterThanOrEqualTo(2);
        assertThat(JsonPath.<String>read(res, "$.data.unitLabel")).isEqualTo("1일 대관 기준");
    }

    @Test
    void 시세_API는_잘못된_카테고리와_빠진_카테고리를_400으로_알려준다() throws Exception {
        String invalid = mockMvc.perform(auth(get("/api/stats/prices?category=ACCOMMODATION"), guestToken))
                .andExpect(status().isBadRequest()).andReturn().getResponse().getContentAsString();
        assertThat(JsonPath.<String>read(invalid, "$.message")).contains("category", "PENSION");

        mockMvc.perform(auth(get("/api/stats/prices"), guestToken))
                .andExpect(status().isBadRequest());
    }

    // ---------- helpers ----------

    private long reserve(String token) throws Exception {
        String body = mockMvc.perform(auth(post("/api/reservations"), token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("optionId", pensionOptionId, "startDate", START.toString(),
                                "endDate", END.toString(), "headcount", 10))))
                .andExpect(status().is2xxSuccessful())
                .andReturn().getResponse().getContentAsString();
        return ((Number) JsonPath.read(body, "$.data.reservationId")).longValue();
    }

    private String prepareFor(long reservationId, String method) throws Exception {
        String prepare = pay("/api/payments/prepare", guestToken, Map.of("reservationId", reservationId, "method", method));
        return JsonPath.read(prepare, "$.data.paymentId");
    }

    private String pay(String path, String token, Map<String, Object> body) throws Exception {
        return mockMvc.perform(auth(post(path), token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(body)))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
    }

    private String aiPick(String path, String token, Map<String, Object> body) throws Exception {
        entityManager.flush();
        entityManager.clear();
        return pay(path, token, body);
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
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        return JsonPath.read(login, "$.data.token");
    }

    private long createService(String token, String title, String category, String region) throws Exception {
        String body = mockMvc.perform(auth(post("/api/services"), token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("title", title, "description", "설명", "region", region, "category", category))))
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
