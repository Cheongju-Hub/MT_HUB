package com.example.mthub.common;

import com.example.mthub.auth.AuthService;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableScheduling;
import org.springframework.scheduling.annotation.Scheduled;

@Slf4j
@Configuration
@EnableScheduling
@RequiredArgsConstructor
public class SchedulingConfig {

    private final AuthService authService;

    // 만료된 리프레시 토큰이 쌓이지 않게 매일 새벽에 정리
    @Scheduled(cron = "0 30 4 * * *")
    public void purgeExpiredRefreshTokens() {
        int deleted = authService.purgeExpired();
        log.info("만료된 리프레시 토큰 {}건 정리", deleted);
    }
}
