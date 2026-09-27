package com.example.mthub.matching.dto;

import jakarta.validation.constraints.NotBlank;

public record MatchSearchRequest(
        @NotBlank String query
) {
}
