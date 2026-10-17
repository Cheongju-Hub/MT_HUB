package com.example.mthub.auth;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.common.ratelimit.SlidingWindowLimiter;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.util.Locale;

// ✅ 계정(이메일) 하나에 대한 로그인 실패 횟수 제한 — 여러 IP 로 바꿔 가며 비밀번호를 대입하는 공격을 막는다
// 최근 lockMinutes 안에 maxFailures 번 실패하면 그 시간 동안은 비밀번호가 맞아도 로그인할 수 없다 (성공하면 횟수 초기화)
// 가입되지 않은 이메일도 같은 방식으로 세어서, 응답만으로 가입 여부를 알 수 없게 한다
@Component
public class LoginAttemptLimiter {

    private final SlidingWindowLimiter failures;

    public LoginAttemptLimiter(
            @Value("${auth.login.max-failures:5}") int maxFailures,
            @Value("${auth.login.lock-minutes:10}") int lockMinutes) {
        this.failures = new SlidingWindowLimiter(maxFailures, Duration.ofMinutes(lockMinutes));
    }

    public void ensureNotLocked(String email) {
        if (failures.isLimited(key(email))) {
            throw new CustomException(ErrorCode.TOO_MANY_LOGIN_ATTEMPTS);
        }
    }

    public void recordFailure(String email) {
        failures.record(key(email));
    }

    public void reset(String email) {
        failures.clear(key(email));
    }

    private static String key(String email) {
        return email == null ? "" : email.trim().toLowerCase(Locale.ROOT);
    }
}
