package com.example.mthub.post.entity;

public enum PostCategory {
    PENSION(CategoryGroup.LODGING, PriceBasis.PER_ROOM_PER_NIGHT),
    CHARTER_BUS(null, PriceBasis.PER_VEHICLE_PER_DAY),
    RESTAURANT(null, PriceBasis.PER_PERSON),
    WORKSHOP(null, PriceBasis.PER_DAY),
    PARTY_ROOM(null, PriceBasis.PER_DAY);

    // 어느 그룹에도 속하지 않는 카테고리는 null
    private final CategoryGroup group;
    private final PriceBasis priceBasis;

    PostCategory(CategoryGroup group, PriceBasis priceBasis) {
        this.group = group;
        this.priceBasis = priceBasis;
    }

    public CategoryGroup getGroup() {
        return group;
    }

    public PriceBasis getPriceBasis() {
        return priceBasis;
    }
}
