package com.example.mthub.matching.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.matching.dto.ParsedCriteria;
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
              "region": string | null,          // 시/도 단위 지역명 (예: "강원도", "경기도"). 명시 안 되면 null
              "startDate": "YYYY-MM-DD" | null,  // 오늘(%s) 기준 상대 표현("다음주", "10월 15일" 등)은 절대 날짜로 환산. 연도가 없으면 오늘 이후 가장 가까운 날짜로 해석(이미 지난 달/일이면 다음 해)
              "endDate": "YYYY-MM-DD" | null,    // "1박"이면 startDate+1일. 기간이 불명확하면 null
              "headcount": integer | null,
              "budgetMin": integer | null,       // 반드시 '그룹 전체 총액'(원) 기준. "1인당 3~5만원, 20명"이면 3만*20=60만을 budgetMin으로
              "budgetMax": integer | null,       // 위와 동일 로직으로 상한 계산. 범위가 아니라 단일 금액이면 min=max로
              "category": "PENSION" | "CHARTER_BUS" | "RESTAURANT" | "WORKSHOP" | "PARTY_ROOM" | null, // 원문이 아래 유형을 직접 가리킬 때만 지정: 펜션/풀빌라=PENSION, 전세버스=CHARTER_BUS, 식당/단체식사=RESTAURANT, 워크숍 공간=WORKSHOP, 파티룸=PARTY_ROOM. 그 외에는 억지로 끼워 맞추지 말고 null
              "categoryGroup": "LODGING" | null, // "숙소", "숙박", "잘 곳"처럼 숙박 시설 전반을 포괄적으로 말했을 때만 LODGING. 민박/호텔/리조트/게스트하우스처럼 아직 개별 카테고리가 없는 숙박 유형도 LODGING. 이때 category는 null. 펜션/풀빌라를 직접 말했다면 category=PENSION 이고 categoryGroup은 null
              "amenities": string[]              // 원문에 언급된 원하는 시설/조건 키워드 그대로 (예: ["바베큐", "노래방", "주차"]). 없으면 빈 배열
            }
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
            log.info("OpenAI 조건 분석 결과: {}", criteria);
            log.debug("OpenAI 조건 분석 원문: {}", abbreviate(query));
            return criteria;
        } catch (Exception e) {
            log.warn("OpenAI 응답 해석 실패: {} / content={}", e.toString(), abbreviate(content));
            throw new CustomException(ErrorCode.MATCH_PARSE_FAILED);
        }
    }

    private static String abbreviate(String text) {
        if (text == null) return "";
        String oneLine = text.replaceAll("\\s+", " ");
        return oneLine.length() <= 300 ? oneLine : oneLine.substring(0, 300) + "...";
    }
}
