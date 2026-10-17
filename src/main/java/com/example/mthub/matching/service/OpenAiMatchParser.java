package com.example.mthub.matching.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.matching.dto.ParsedCriteria;
import com.example.mthub.post.entity.CategoryGroup;
import com.example.mthub.post.entity.PostCategory;
import com.fasterxml.jackson.databind.DeserializationFeature;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientResponseException;

import java.time.LocalDate;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

// ✅ 자유 텍스트 조건 → GPT(mini 모델)로 구조화된 조건 추출
// OpenAI Chat Completions API를 JSON 모드로 호출 — SDK 없이 기존 OAuth 클라이언트와 같은
// RestClient 패턴 그대로 사용
@Slf4j
@Component
public class OpenAiMatchParser {

    private static final int MAX_OUTPUT_TOKENS = 400; // 조건 JSON 하나면 충분 — 응답이 길어져 비용이 새지 않게 상한을 둔다

    private final ObjectMapper objectMapper;
    private final RestClient restClient;

    @Value("${openai.api-key}")
    private String apiKey;

    @Value("${openai.model}")
    private String model;

    public OpenAiMatchParser(ObjectMapper objectMapper) {
        this.objectMapper = objectMapper;
        // 타임아웃이 없으면 OpenAI 쪽이 느려질 때 요청 스레드가 그대로 붙잡힌다
        SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(5_000);
        factory.setReadTimeout(20_000);
        this.restClient = RestClient.builder().requestFactory(factory).build();
    }

    // 키가 설정되지 않은 환경(로컬, 아직 키를 못 받은 배포)에서는 호출하지 않고 호출부가 대체 경로를 쓰게 한다
    public boolean isAvailable() {
        return apiKey != null && !apiKey.isBlank();
    }

    private static final String SYSTEM_PROMPT_TEMPLATE = """
            너는 MT(모임 여행) 예약 플랫폼의 자연어 조건 분석기야. 사용자가 자유롭게 적은 요청 문장에서
            아래 JSON 스키마에 맞는 값만 추출해서 JSON으로만 답해. 스키마에 없는 필드는 절대 추가하지 마.

            {
              "region": string | null,          // 원문에 나온 가장 구체적인 지역명 그대로 (시/군/구까지 나왔으면 그것으로. 예: "가평", "경기도 가평", "청주", "강원도"). 도 단위로 뭉뚱그리지 마라. 지역이 없으면 null
              "startDate": "YYYY-MM-DD" | null,  // 오늘(%s) 기준 상대 표현("다음주", "10월 15일" 등)은 절대 날짜로 환산. 연도가 없으면 오늘 이후 가장 가까운 날짜로 해석(이미 지난 달/일이면 다음 해)
              "endDate": "YYYY-MM-DD" | null,    // "1박"이면 startDate+1일. 기간이 불명확하면 null
              "headcount": integer | null,
              "budgetMin": integer | null,       // 반드시 '그룹 전체 총액'(원) 기준. "1인당 3~5만원, 20명"이면 3만*20=60만을 budgetMin으로
              "budgetMax": integer | null,       // 위와 동일 로직으로 상한 계산. 범위가 아니라 단일 금액이면 min=max로
              "category": "PENSION" | "CHARTER_BUS" | "RESTAURANT" | "WORKSHOP" | "PARTY_ROOM" | null, // 원문이 아래 유형을 직접 가리킬 때만 지정, 그 외에는 억지로 끼워 맞추지 말고 null
                                                 //   PENSION: 펜션, 풀빌라 / CHARTER_BUS: 전세버스, 관광버스, 단체 이동 차량
                                                 //   RESTAURANT: 식당, 단체 식사, 회식 / PARTY_ROOM: 파티룸, 생일파티, 파티 공간 대관
                                                 //   WORKSHOP: 워크숍, 세미나, 회의, 교육, 강의, 단체 모임을 할 수 있는 공간·장소·대관 (잠자는 숙소가 아님)
                                                 //   유형을 가리키는 말(펜션, 풀빌라, 전세버스, 식당, 워크숍, 파티룸 등)이 원문에 직접 나올 때만 지정한다.
                                                 //   바베큐장·노래방 같은 시설이나 "1박" 같은 일정만으로 유형을 추측하지 마라 (숙박 문맥이면 category는 null, categoryGroup은 LODGING)
              "categoryGroup": "LODGING" | null, // 잠을 잘 곳(숙박)을 포괄적으로 찾을 때만 LODGING: "숙소", "숙박", "잘 곳", "묵을 곳", 1박 이상의 숙박 문맥, 민박/호텔/리조트/게스트하우스(아직 개별 카테고리 없음). 이때 category는 null.
                                                 //   '공간', '장소', '대관'만 있고 숙박 이야기가 없으면 LODGING 이 아니다. 펜션/풀빌라를 직접 말했다면 category=PENSION 이고 categoryGroup은 null
              "amenities": string[]              // 원문에 언급된 원하는 시설/조건 키워드 그대로 (예: ["바베큐", "노래방", "주차"]). 없으면 빈 배열
            }

            예시 (입력 -> 출력):
            가평 풀빌라 펜션 30명 바베큐 -> {"region":"가평","startDate":null,"endDate":null,"headcount":30,"budgetMin":null,"budgetMax":null,"category":"PENSION","categoryGroup":null,"amenities":["바베큐"]}
            워크숍 할 수 있는 공간 20명 -> {"region":null,"startDate":null,"endDate":null,"headcount":20,"budgetMin":null,"budgetMax":null,"category":"WORKSHOP","categoryGroup":null,"amenities":[]}
            숙소 추천해줘 40명 -> {"region":null,"startDate":null,"endDate":null,"headcount":40,"budgetMin":null,"budgetMax":null,"category":null,"categoryGroup":"LODGING","amenities":[]}
            생일 파티룸 8명 대관 -> {"region":null,"startDate":null,"endDate":null,"headcount":8,"budgetMin":null,"budgetMax":null,"category":"PARTY_ROOM","categoryGroup":null,"amenities":[]}
            식당 50명 1인당 2만원 -> {"region":null,"startDate":null,"endDate":null,"headcount":50,"budgetMin":1000000,"budgetMax":1000000,"category":"RESTAURANT","categoryGroup":null,"amenities":[]}
            """;

    @SuppressWarnings("unchecked")
    public ParsedCriteria parse(String query) {
        String systemPrompt = SYSTEM_PROMPT_TEMPLATE.formatted(LocalDate.now());

        Map<String, Object> requestBody = new HashMap<>();
        requestBody.put("model", model);
        requestBody.put("response_format", Map.of("type", "json_object"));
        requestBody.put("max_completion_tokens", MAX_OUTPUT_TOKENS);
        // 추론 계열 모델(gpt-5, o-시리즈)은 temperature 를 바꾸면 400 이라, gpt-4 계열일 때만 0으로 고정한다
        if (model.startsWith("gpt-4")) {
            requestBody.put("temperature", 0);
        }
        requestBody.put("messages", List.of(
                Map.of("role", "system", "content", systemPrompt),
                Map.of("role", "user", "content", query)));

        Map<String, Object> response;
        try {
            response = restClient.post()
                    .uri("https://api.openai.com/v1/chat/completions")
                    .header("Authorization", "Bearer " + apiKey)
                    .contentType(MediaType.APPLICATION_JSON)
                    .body(requestBody)
                    .retrieve()
                    .body(Map.class);
        } catch (RestClientResponseException e) {
            // 키 오류(401), 한도 초과(429), 잘못된 모델명(404) 등 원인을 바로 알 수 있게 상태와 응답 일부를 남긴다 (키는 남기지 않는다)
            log.warn("OpenAI 호출 실패: status={} body={}", e.getStatusCode().value(), abbreviate(e.getResponseBodyAsString()));
            throw new CustomException(ErrorCode.MATCH_PARSE_FAILED);
        } catch (Exception e) {
            log.warn("OpenAI 호출 실패: {}", e.toString());
            throw new CustomException(ErrorCode.MATCH_PARSE_FAILED);
        }

        String content = null;
        try {
            List<Map<String, Object>> choices = (List<Map<String, Object>>) response.get("choices");
            Map<String, Object> message = (Map<String, Object>) choices.get(0).get("message");
            content = (String) message.get("content");
            ParsedCriteria criteria = objectMapper.readerFor(ParsedCriteria.class)
                    .with(DeserializationFeature.READ_UNKNOWN_ENUM_VALUES_AS_NULL)
                    .readValue(content);
            criteria = rollPastDatesForward(criteria, LocalDate.now());
            criteria = groundCategory(criteria, query);
            log.info("OpenAI 조건 분석 결과: {}", criteria);
            log.debug("OpenAI 조건 분석 원문: {}", abbreviate(query));
            return criteria;
        } catch (Exception e) {
            log.warn("OpenAI 응답 해석 실패: {} / content={}", e.toString(), abbreviate(content));
            throw new CustomException(ErrorCode.MATCH_PARSE_FAILED);
        }
    }

    // 카테고리별로 원문에 나와야 하는 말 — 모델이 "1박", "바베큐장"만 보고 펜션이라고 추측하는 것을 걸러낸다
    // 새 카테고리를 추가하면 여기에도 말을 추가한다 (없으면 그 카테고리는 확인 없이 그대로 쓴다)
    private static final Map<PostCategory, List<String>> CATEGORY_KEYWORDS = Map.of(
            PostCategory.PENSION, List.of("펜션", "풀빌라", "빌라", "독채"),
            PostCategory.CHARTER_BUS, List.of("버스", "전세", "관광", "차량", "셔틀"),
            PostCategory.RESTAURANT, List.of("식당", "식사", "회식", "뷔페", "맛집", "고기", "밥", "도시락", "케이터링"),
            PostCategory.WORKSHOP, List.of("워크숍", "워크샵", "세미나", "회의", "교육", "강의", "연수", "행사장"),
            PostCategory.PARTY_ROOM, List.of("파티", "생일", "대관", "룸"));

    // ✅ 모델이 정한 category 가 원문에 근거가 없으면 낮춘다 — 숙박 계열이면 숙박 그룹으로(더 넓게), 아니면 필터 없음으로
    // 잘못된 카테고리로 필터하면 맞는 서비스가 통째로 빠지지만, 넓게 찾으면 점수에서 걸러지므로 안전한 쪽으로 틀리게 한다
    static ParsedCriteria groundCategory(ParsedCriteria c, String query) {
        PostCategory category = c.category();
        List<String> keywords = category == null ? null : CATEGORY_KEYWORDS.get(category);
        if (keywords == null || keywords.stream().anyMatch(query::contains)) {
            return c;
        }
        CategoryGroup group = c.categoryGroup() != null ? c.categoryGroup() : category.getGroup();
        return new ParsedCriteria(c.region(), c.startDate(), c.endDate(), c.headcount(),
                c.budgetMin(), c.budgetMax(), null, group, c.amenities());
    }

    // ✅ 연도 없이 "10월 15일"이라고 쓰면 모델이 올해로 해석해서 이미 지난 날짜가 나올 수 있다 (프롬프트로 지시해도 지켜지지 않았음)
    // 예약은 과거 날짜로 할 수 없으니, 시작일이 오늘보다 이전이면 오늘 이후가 될 때까지 해를 넘겨서 시작일과 종료일을 같이 옮긴다
    static ParsedCriteria rollPastDatesForward(ParsedCriteria c, LocalDate today) {
        if (c.startDate() == null && c.endDate() != null) {
            // 시작일 없이 종료일만 나온 값은 앞뒤가 맞지 않는 추측이라 버린다 ("1박"만 있고 날짜가 없는 문장에서 나옴)
            return new ParsedCriteria(c.region(), null, null, c.headcount(),
                    c.budgetMin(), c.budgetMax(), c.category(), c.categoryGroup(), c.amenities());
        }
        if (c.startDate() == null || !c.startDate().isBefore(today)) {
            return c;
        }
        long years = 1;
        while (c.startDate().plusYears(years).isBefore(today)) {
            years++;
        }
        LocalDate end = c.endDate() == null ? null : c.endDate().plusYears(years);
        return new ParsedCriteria(c.region(), c.startDate().plusYears(years), end, c.headcount(),
                c.budgetMin(), c.budgetMax(), c.category(), c.categoryGroup(), c.amenities());
    }

    private static String abbreviate(String text) {
        if (text == null) return "";
        String oneLine = text.replaceAll("\\s+", " ");
        return oneLine.length() <= 300 ? oneLine : oneLine.substring(0, 300) + "...";
    }
}
