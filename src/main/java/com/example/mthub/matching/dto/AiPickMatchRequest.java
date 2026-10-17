package com.example.mthub.matching.dto;

import com.example.mthub.post.entity.PostCategory;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

import java.util.Map;

// 프론트 AI 픽 화면의 매칭 요청 (docs/ai_pick_api.md) — conditions 는 요청서 입력값(참고용)
public record AiPickMatchRequest(
        @NotBlank @Size(max = 300) String query,
        PostCategory category,
        Map<String, Object> conditions
) {
}
