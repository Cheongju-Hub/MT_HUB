package com.example.mthub.common.ratelimit;

import java.time.Duration;
import java.util.ArrayDeque;
import java.util.Deque;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

// ✅ 키(IP, 이메일 등)별 슬라이딩 윈도우 호출 제한 — 최근 window 안에 limit 번까지만 허용한다
// 서버가 여러 대로 늘면 서버마다 따로 세므로 한도가 서버 수만큼 늘어난다 (지금은 1대)
public class SlidingWindowLimiter {

    private static final int CLEANUP_THRESHOLD = 10_000;

    private final int limit;
    private final long windowMillis;
    private final Map<String, Deque<Long>> hitsByKey = new ConcurrentHashMap<>();

    public SlidingWindowLimiter(int limit, Duration window) {
        this.limit = limit;
        this.windowMillis = window.toMillis();
    }

    /** 한도 안이면 이번 호출을 기록하고 true, 넘었으면 기록하지 않고 false */
    public boolean tryAcquire(String key) {
        return tryAcquire(key, System.currentTimeMillis());
    }

    public boolean tryAcquire(String key, long nowMillis) {
        Deque<Long> hits = hitsByKey.computeIfAbsent(key, k -> new ArrayDeque<>());
        synchronized (hits) {
            prune(hits, nowMillis);
            if (hits.size() >= limit) return false;
            hits.addLast(nowMillis);
        }
        cleanupIfLarge(nowMillis);
        return true;
    }

    /** 기록하지 않고 지금 한도에 걸려 있는지만 확인 */
    public boolean isLimited(String key) {
        return isLimited(key, System.currentTimeMillis());
    }

    public boolean isLimited(String key, long nowMillis) {
        Deque<Long> hits = hitsByKey.get(key);
        if (hits == null) return false;
        synchronized (hits) {
            prune(hits, nowMillis);
            return hits.size() >= limit;
        }
    }

    /** 한도 확인 없이 호출만 기록 (실패 횟수 세기용) */
    public void record(String key) {
        record(key, System.currentTimeMillis());
    }

    public void record(String key, long nowMillis) {
        Deque<Long> hits = hitsByKey.computeIfAbsent(key, k -> new ArrayDeque<>());
        synchronized (hits) {
            prune(hits, nowMillis);
            hits.addLast(nowMillis);
        }
        cleanupIfLarge(nowMillis);
    }

    public void clear(String key) {
        hitsByKey.remove(key);
    }

    private void prune(Deque<Long> hits, long nowMillis) {
        long windowStart = nowMillis - windowMillis;
        while (!hits.isEmpty() && hits.peekFirst() <= windowStart) {
            hits.pollFirst();
        }
    }

    // 한 번 쓰고 오지 않는 키가 쌓여 메모리가 새지 않게, 많아지면 창이 지난 키를 정리한다
    private void cleanupIfLarge(long nowMillis) {
        if (hitsByKey.size() < CLEANUP_THRESHOLD) return;
        hitsByKey.entrySet().removeIf(e -> {
            synchronized (e.getValue()) {
                prune(e.getValue(), nowMillis);
                return e.getValue().isEmpty();
            }
        });
    }
}
