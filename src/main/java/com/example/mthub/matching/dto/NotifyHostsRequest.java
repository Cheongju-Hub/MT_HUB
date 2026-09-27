package com.example.mthub.matching.dto;

import jakarta.validation.constraints.NotEmpty;

import java.util.List;

public record NotifyHostsRequest(
        @NotEmpty List<Long> serviceIds
) {
}
