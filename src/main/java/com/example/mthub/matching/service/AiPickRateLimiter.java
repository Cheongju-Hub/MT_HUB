package com.example.mthub.matching.service;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.util.ArrayDeque;
import java.util.Deque;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

// ✅ 사용자별 OpenAI 호출 한도 — 같은 사용자가 짧은 시간에 반복 호출해서 비용이 새는 것을 막는다 (분당 N회, 슬라이딩 윈도우)
// 서버가 여러 대로 늘면 서버마다 따로 세므로 한도가 서버 수만큼 늘어난다 (지금은 1대)
@Component
public class AiPickRateLimiter {

    private static final Duration WINDOW = Duration.ofMinutes(1);

    private final int limitPerMinute;
    private final Map<Long, Deque<Long>> callsByUser = new ConcurrentHashMap<>();

    public AiPickRateLimiter(@Value("${openai.rate-limit-per-minute:10}") int limitPerMinute) {
        this.limitPerMinute = limitPerMinute;
    }

    /** 한도 안이면 이번 호출을 기록하고 true, 넘었으면 기록하지 않고 false */
    public boolean tryAcquire(Long userId) {
        return tryAcquire(userId, System.currentTimeMillis());
    }

    boolean tryAcquire(Long userId, long nowMillis) {
        Deque<Long> calls = callsByUser.computeIfAbsent(userId, id -> new ArrayDeque<>());
        synchronized (calls) {
            long windowStart = nowMillis - WINDOW.toMillis();
            while (!calls.isEmpty() && calls.peekFirst() <= windowStart) {
                calls.pollFirst();
            }
            if (calls.size() >= limitPerMinute) {
                return false;
            }
            calls.addLast(nowMillis);
            return true;
        }
    }
}
