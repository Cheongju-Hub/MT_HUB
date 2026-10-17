package com.example.mthub.auth.dto;

// 새로 발급한 토큰 묶음 — token 은 짧게 쓰는 액세스 토큰, refreshToken 은 액세스 토큰이 만료됐을 때 새로 받는 데 쓴다
public record TokenResponse(
        String token,
        String refreshToken,
        long expiresIn // 액세스 토큰이 유효한 시간(초)
) {
}
