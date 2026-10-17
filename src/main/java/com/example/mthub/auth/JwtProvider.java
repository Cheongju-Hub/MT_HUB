package com.example.mthub.auth;

import io.jsonwebtoken.Claims;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import javax.crypto.SecretKey;
import java.nio.charset.StandardCharsets;
import java.util.Date;
import java.util.UUID;

// ✅ 액세스 토큰 발급/검증 — 짧게 쓰는 JWT (기본 30분). 만료되면 리프레시 토큰으로 새로 받는다 (AuthService)
@Slf4j
@Component
public class JwtProvider {

    // application.yaml 의 기본값 — 저장소에 공개돼 있으므로 배포에서는 반드시 JWT_SECRET 으로 바꿔야 한다
    static final String PUBLIC_DEFAULT_SECRET = "mthub-secret-key-must-be-at-least-256-bits-long-for-hs256";

    private final SecretKey key;
    private final long accessExpirationMs;

    /** 검증을 통과한 토큰에서 읽은 값 */
    public record AccessClaims(Long userId, String jti, long expiresAtMillis) {
    }

    public JwtProvider(
            @Value("${jwt.secret}") String secret,
            @Value("${jwt.access-expiration-ms}") long accessExpirationMs) {
        // HS256 은 키가 32바이트(256비트) 미만이면 서명이 약해진다 — 시작 단계에서 막는다
        if (secret == null || secret.getBytes(StandardCharsets.UTF_8).length < 32) {
            throw new IllegalStateException("jwt.secret(JWT_SECRET)은 32바이트 이상이어야 합니다.");
        }
        if (PUBLIC_DEFAULT_SECRET.equals(secret)) {
            log.warn("⚠ 저장소에 공개된 기본 JWT 비밀키를 쓰고 있습니다. 배포 환경에서는 JWT_SECRET 환경변수로 새 값을 설정하세요.");
        }
        this.key = Keys.hmacShaKeyFor(secret.getBytes(StandardCharsets.UTF_8));
        this.accessExpirationMs = accessExpirationMs;
    }

    public String generate(Long userId) {
        long now = System.currentTimeMillis();
        return Jwts.builder()
                .id(UUID.randomUUID().toString()) // 로그아웃한 토큰을 바로 막기 위한 식별자
                .subject(String.valueOf(userId))
                .issuedAt(new Date(now))
                .expiration(new Date(now + accessExpirationMs))
                .signWith(key)
                .compact();
    }

    public long accessExpirationSeconds() {
        return accessExpirationMs / 1000;
    }

    /** 서명, 만료를 검증하고 값을 읽는다. 유효하지 않으면 예외 */
    public AccessClaims parse(String token) {
        Claims claims = Jwts.parser()
                .verifyWith(key)
                .build()
                .parseSignedClaims(token)
                .getPayload();
        return new AccessClaims(Long.parseLong(claims.getSubject()), claims.getId(), claims.getExpiration().getTime());
    }

    public Long extractUserId(String token) {
        return parse(token).userId();
    }

    public boolean isValid(String token) {
        try {
            parse(token);
            return true;
        } catch (Exception e) {
            return false;
        }
    }
}
