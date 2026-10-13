package com.example.mthub.matching.dto;

import java.util.List;

public record MatchSearchResponse(
        Long matchRequestId,
        ParsedCriteria parsedCriteria,
        List<MatchResultItem> results
) {
}
