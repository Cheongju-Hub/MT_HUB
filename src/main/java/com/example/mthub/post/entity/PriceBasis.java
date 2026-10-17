package com.example.mthub.post.entity;

// ✅ 옵션 가격(service_options.price)이 무엇의 가격인지 — 카테고리마다 고정
// 추천 매칭에서는 이 기준으로 "이번 요청의 예상 총액"을 계산해 사용자 예산(총액)과 비교한다
public enum PriceBasis {
    PER_ROOM_PER_NIGHT(true, "1박", "1박 · 객실 기준"),        // 객실(동) 1개, 1박 — 인원이 많으면 객실을 여러 개 잡음
    PER_VEHICLE_PER_DAY(true, "1대", "1일 · 차량 1대 기준"),   // 차량 1대, 1일 — 인원이 많으면 여러 대
    PER_PERSON(false, "1인", "1인 기준"),                      // 1인당
    PER_DAY(false, "1일", "1일 대관 기준");                    // 장소 1일 대관

    // 수용 인원이 모자랄 때 옵션 수량(객실/차량)을 늘려서 해결할 수 있는지
    private final boolean scalesWithCapacity;
    // 카드에 "1박 20만원~"처럼 붙이는 짧은 단위
    private final String unit;
    // 시세 안내에 쓰는 설명 문구
    private final String statsLabel;

    PriceBasis(boolean scalesWithCapacity, String unit, String statsLabel) {
        this.scalesWithCapacity = scalesWithCapacity;
        this.unit = unit;
        this.statsLabel = statsLabel;
    }

    public boolean scalesWithCapacity() {
        return scalesWithCapacity;
    }

    public String getUnit() {
        return unit;
    }

    public String getStatsLabel() {
        return statsLabel;
    }
}
