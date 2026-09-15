package com.example.mthub.user.dto;

import jakarta.validation.constraints.NotNull;
import lombok.Getter;

@Getter
public class NotificationSettingRequest {

    @NotNull(message = "enabled 값은 필수입니다.")
    private Boolean enabled;
}
