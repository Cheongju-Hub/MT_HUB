package com.example.mthub.auth;

import org.springframework.stereotype.Component;

import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

// ✅ 로그아웃한 액세스 토큰(jti)을 만료 시각까지 기억해서 바로 쓸 수 없게 한다
// 액세스 토큰은 짧게(기본 30분) 쓰므로 만료 시각이 지나면 목록에서 지운다.
// 서버가 여러 대면 서버마다 따로 기억한다 (한 대일 때만 즉시 효과) — 그래도 리프레시 토큰은 DB에서 폐기되므로 최대 액세스 토큰 수명까지만 남는다
@Component
public class AccessTokenDenylist {

    private static final int CLEANUP_THRESHOLD = 1_000;

    private final Map<String, Long> expiryByJti = new ConcurrentHashMap<>();

    public void deny(String jti, long expiresAtMillis) {
        if (jti == null) return;
        expiryByJti.put(jti, expiresAtMillis);
        if (expiryByJti.size() > CLEANUP_THRESHOLD) {
            long now = System.currentTimeMillis();
            expiryByJti.entrySet().removeIf(e -> e.getValue() <= now);
        }
    }

    public boolean isDenied(String jti) {
        if (jti == null) return false;
        Long expiresAt = expiryByJti.get(jti);
        if (expiresAt == null) return false;
        if (expiresAt <= System.currentTimeMillis()) {
            expiryByJti.remove(jti);
            return false;
        }
        return true;
    }
}
