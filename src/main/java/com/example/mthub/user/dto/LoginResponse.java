package com.example.mthub.user.dto;

import com.example.mthub.auth.dto.TokenResponse;
import com.example.mthub.user.entity.User;
import lombok.Getter;

@Getter
public class LoginResponse {

    private final Long userId;
    private final String email;
    private final String name;
    private final String token;        // 짧게 쓰는 액세스 토큰
    private final String refreshToken; // 액세스 토큰이 만료되면 새로 받는 데 쓰는 토큰
    private final long expiresIn;      // 액세스 토큰이 유효한 시간(초)

    public LoginResponse(User user, TokenResponse tokens) {
        this.userId = user.getUserId();
        this.email = user.getEmail();
        this.name = user.getName();
        this.token = tokens.token();
        this.refreshToken = tokens.refreshToken();
        this.expiresIn = tokens.expiresIn();
    }
}
