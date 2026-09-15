package com.example.mthub.user.dto;

import com.example.mthub.user.entity.User;
import lombok.Getter;

import java.time.LocalDateTime;

@Getter
public class UserResponse {

    private final Long userId;
    private final String email;
    private final String name;
    private final String phone;
    private final Boolean notificationsEnabled;
    private final LocalDateTime createdAt;

    public UserResponse(User user) {
        this.userId = user.getUserId();
        this.email = user.getEmail();
        this.name = user.getName();
        this.phone = user.getPhone();
        this.notificationsEnabled = user.getNotificationsEnabled();
        this.createdAt = user.getCreatedAt();
    }
}