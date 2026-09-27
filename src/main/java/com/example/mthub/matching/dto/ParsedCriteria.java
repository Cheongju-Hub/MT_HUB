package com.example.mthub.matching.dto;

import java.time.LocalDate;
import java.util.List;

// ✅ GPT가 자유 텍스트에서 뽑아낸 구조화 조건 — OpenAI 응답 JSON을 그대로 이 모양으로 역직렬화
public record ParsedCriteria(
        String region,
        LocalDate startDate,
        LocalDate endDate,
        Integer headcount,
        Integer budgetMin, // 총 예산(원) — "1인당 3만원, 20명"처럼 왔어도 GPT가 총액으로 환산해서 반환
        Integer budgetMax,
        String category,   // ACCOMMODATION | BUS | EQUIPMENT | CATERING | ETC | null
        List<String> amenities
) {
    public String amenitiesAsCsv() {
        return amenities == null || amenities.isEmpty() ? null : String.join(",", amenities);
    }
}
