package com.example.mthub.matching.dto;

import com.example.mthub.post.entity.PostCategory;
import jakarta.validation.constraints.NotEmpty;

import java.util.List;
import java.util.Map;

public record AiPickNotifyRequest(
        String query,
        PostCategory category,
        Map<String, Object> conditions,
        @NotEmpty List<Long> serviceIds
) {
}
