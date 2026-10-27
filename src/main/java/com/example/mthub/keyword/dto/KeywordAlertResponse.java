package com.example.mthub.keyword.dto;

import com.example.mthub.keyword.entity.KeywordAlert;
import lombok.Getter;

import java.time.LocalDateTime;

@Getter
public class KeywordAlertResponse {

    private final Long alertId;
    private final String keyword;
    private final LocalDateTime createdAt;

    public KeywordAlertResponse(KeywordAlert alert) {
        this.alertId = alert.getAlertId();
        this.keyword = alert.getKeyword();
        this.createdAt = alert.getCreatedAt();
    }
}
