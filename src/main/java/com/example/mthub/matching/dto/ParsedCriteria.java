package com.example.mthub.matching.dto;

import com.example.mthub.post.entity.CategoryGroup;
import com.example.mthub.post.entity.PostCategory;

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
        PostCategory category, // 구체적인 카테고리를 직접 말했을 때. GPT가 정의 외 값을 주면 null 로 역직렬화됨
        CategoryGroup categoryGroup, // "숙소"처럼 포괄적으로 말했을 때. category 가 있으면 category 가 우선
        List<String> amenities
) {
    public String amenitiesAsCsv() {
        return amenities == null || amenities.isEmpty() ? null : String.join(",", amenities);
    }

    public boolean hasCategoryFilter() {
        return category != null || categoryGroup != null;
    }

    // ✅ 카테고리 하드 필터 — 구체 카테고리 > 그룹 > 필터 없음 순으로 적용
    public boolean matchesCategory(PostCategory target) {
        if (category != null) return category == target;
        if (categoryGroup != null) return target != null && target.getGroup() == categoryGroup;
        return true;
    }
}
