package com.example.mthub.user.dto;

import com.example.mthub.user.entity.User;
import lombok.Getter;

@Getter
public class LoginResponse {

    private final Long userId;
    private final String email;
    private final String name;
    private final String token;

    public LoginResponse(User user, String token) {
        this.userId = user.getUserId();
        this.email = user.getEmail();
        this.name = user.getName();
        this.token = token;
    }
}
