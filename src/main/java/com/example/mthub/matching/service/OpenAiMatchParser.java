package com.example.mthub.matching.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.matching.dto.ParsedCriteria;
import com.fasterxml.jackson.databind.DeserializationFeature;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.RequiredArgsConstructor;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;

// ✅ 자유 텍스트 조건 → GPT(mini 모델)로 구조화된 조건 추출
// OpenAI Chat Completions API를 JSON 모드로 호출 — SDK 없이 기존 OAuth 클라이언트와 같은
// RestClient 패턴 그대로 사용
@Component
@RequiredArgsConstructor
public class OpenAiMatchParser {

    private final ObjectMapper objectMapper;
    private final RestClient restClient = RestClient.create();

    @Value("${openai.api-key}")
    private String apiKey;

    @Value("${openai.model}")
    private String model;

    // 키가 설정되지 않은 환경(로컬, 아직 키를 못 받은 배포)에서는 호출하지 않고 호출부가 대체 경로를 쓰게 한다
    public boolean isAvailable() {
        return apiKey != null && !apiKey.isBlank();
    }

    private static final String SYSTEM_PROMPT_TEMPLATE = """
            너는 MT(모임 여행) 예약 플랫폼의 자연어 조건 분석기야. 사용자가 자유롭게 적은 요청 문장에서
            아래 JSON 스키마에 맞는 값만 추출해서 JSON으로만 답해. 스키마에 없는 필드는 절대 추가하지 마.

            {
              "region": string | null,          // 시/도 단위 지역명 (예: "강원도", "경기도"). 명시 안 되면 null
              "startDate": "YYYY-MM-DD" | null,  // 오늘(%s) 기준 상대 표현("다음주", "10월 15일" 등)은 절대 날짜로 환산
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

        Map<String, Object> requestBody = Map.of(
                "model", model,
                "response_format", Map.of("type", "json_object"),
                "temperature", 0,
                "messages", List.of(
                        Map.of("role", "system", "content", systemPrompt),
                        Map.of("role", "user", "content", query)
                )
        );

        Map<String, Object> response;
        try {
            response = restClient.post()
                    .uri("https://api.openai.com/v1/chat/completions")
                    .header("Authorization", "Bearer " + apiKey)
                    .contentType(MediaType.APPLICATION_JSON)
                    .body(requestBody)
                    .retrieve()
                    .body(Map.class);
        } catch (Exception e) {
            throw new CustomException(ErrorCode.MATCH_PARSE_FAILED);
        }

        try {
            @SuppressWarnings("unchecked")
            List<Map<String, Object>> choices = (List<Map<String, Object>>) response.get("choices");
            @SuppressWarnings("unchecked")
            Map<String, Object> message = (Map<String, Object>) choices.get(0).get("message");
            String content = (String) message.get("content");
            return objectMapper.readerFor(ParsedCriteria.class)
                    .with(DeserializationFeature.READ_UNKNOWN_ENUM_VALUES_AS_NULL)
                    .readValue(content);
        } catch (Exception e) {
            throw new CustomException(ErrorCode.MATCH_PARSE_FAILED);
        }
    }
}
