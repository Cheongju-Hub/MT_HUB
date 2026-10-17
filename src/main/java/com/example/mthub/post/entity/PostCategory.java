package com.example.mthub.post.entity;

public enum PostCategory {
    PENSION(CategoryGroup.LODGING, PriceBasis.PER_ROOM_PER_NIGHT, "펜션"),
    CHARTER_BUS(null, PriceBasis.PER_VEHICLE_PER_DAY, "전세버스"),
    RESTAURANT(null, PriceBasis.PER_PERSON, "식당"),
    WORKSHOP(null, PriceBasis.PER_DAY, "워크숍"),
    PARTY_ROOM(null, PriceBasis.PER_DAY, "파티룸");

    // 어느 그룹에도 속하지 않는 카테고리는 null
    private final CategoryGroup group;
    private final PriceBasis priceBasis;
    // 사용자에게 보여주는 이름 (추천 결과의 "일치한 조건" 표시 등)
    private final String label;

    PostCategory(CategoryGroup group, PriceBasis priceBasis, String label) {
        this.group = group;
        this.priceBasis = priceBasis;
        this.label = label;
    }

    public CategoryGroup getGroup() {
        return group;
    }

    public PriceBasis getPriceBasis() {
        return priceBasis;
    }

    public String getLabel() {
        return label;
    }
}
