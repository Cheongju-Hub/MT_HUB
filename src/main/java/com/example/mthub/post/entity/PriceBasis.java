package com.example.mthub.post.entity;

// ✅ 옵션 가격(service_options.price)이 무엇의 가격인지 — 카테고리마다 고정
// 추천 매칭에서는 이 기준으로 "이번 요청의 예상 총액"을 계산해 사용자 예산(총액)과 비교한다
public enum PriceBasis {
    PER_ROOM_PER_NIGHT(true),   // 객실(동) 1개, 1박 — 인원이 많으면 객실을 여러 개 잡음
    PER_VEHICLE_PER_DAY(true),  // 차량 1대, 1일 — 인원이 많으면 여러 대
    PER_PERSON(false),          // 1인당
    PER_DAY(false);             // 장소 1일 대관

    // 수용 인원이 모자랄 때 옵션 수량(객실/차량)을 늘려서 해결할 수 있는지
    private final boolean scalesWithCapacity;

    PriceBasis(boolean scalesWithCapacity) {
        this.scalesWithCapacity = scalesWithCapacity;
    }

    public boolean scalesWithCapacity() {
        return scalesWithCapacity;
    }
}
