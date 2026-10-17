package com.example.mthub.auth;

import com.example.mthub.common.ApiResponse;
import com.example.mthub.common.ratelimit.SlidingWindowLimiter;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.MediaType;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.List;

// ✅ 로그인, 가입, 토큰 갱신에 IP별 호출 한도를 둔다 — 비밀번호 대입이나 계정 대량 생성을 막는다
// (계정 하나에 대한 로그인 실패 횟수는 LoginAttemptLimiter 가 따로 막는다)
// 클라이언트 IP 는 server.forward-headers-strategy=native 설정으로, 내부(프록시) 망에서 온 X-Forwarded-For 만 믿고 계산된다
@Slf4j
public class AuthRateLimitFilter extends OncePerRequestFilter {

    private record Rule(String path, SlidingWindowLimiter limiter) {
    }

    private final boolean enabled;
    private final ObjectMapper objectMapper;
    private final List<Rule> rules;

    public AuthRateLimitFilter(boolean enabled, int loginPerMinute, int signupPerHour, int refreshPerMinute,
                               ObjectMapper objectMapper) {
        this.enabled = enabled;
        this.objectMapper = objectMapper;
        this.rules = List.of(
                new Rule("/api/users/login", new SlidingWindowLimiter(loginPerMinute, Duration.ofMinutes(1))),
                new Rule("/api/users/signup", new SlidingWindowLimiter(signupPerHour, Duration.ofHours(1))),
                new Rule("/api/auth/refresh", new SlidingWindowLimiter(refreshPerMinute, Duration.ofMinutes(1))));
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response,
                                    FilterChain filterChain) throws ServletException, IOException {
        if (enabled && "POST".equals(request.getMethod())) {
            for (Rule rule : rules) {
                if (rule.path().equals(request.getRequestURI()) && !rule.limiter().tryAcquire(request.getRemoteAddr())) {
                    // 모든 사용자가 같은 IP 로 보이면(프록시가 실제 IP 를 전달하지 않는 경우) 한도를 서로 나눠 쓰게 되므로, 운영에서 바로 알아챌 수 있게 남긴다
                    log.warn("IP별 호출 한도 초과: path={} ip={} (모든 요청이 같은 IP 로 보이면 프록시의 X-Forwarded-For 설정을 확인하세요)", rule.path(), request.getRemoteAddr());
                    response.setStatus(429);
                    response.setHeader("Retry-After", "60");
                    response.setContentType(MediaType.APPLICATION_JSON_VALUE);
                    response.setCharacterEncoding(StandardCharsets.UTF_8.name());
                    response.getWriter().write(objectMapper.writeValueAsString(
                            ApiResponse.fail("요청이 너무 많아요. 잠시 후 다시 시도해 주세요.")));
                    return;
                }
            }
        }
        filterChain.doFilter(request, response);
    }
}
