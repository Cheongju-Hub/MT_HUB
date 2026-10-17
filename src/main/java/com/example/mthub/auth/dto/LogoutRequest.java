package com.example.mthub.auth.dto;

// 로그아웃할 때 폐기할 리프레시 토큰 (없어도 요청은 성공 처리 — 이미 로그아웃된 상태일 수 있음)
public record LogoutRequest(String refreshToken) {
}
