package com.example.mthub.post.entity;

// ✅ 카테고리를 묶는 상위 분류 — "숙소", "숙박"처럼 포괄적으로 찾을 때 그룹에 속한 카테고리를 전부 대상으로 삼는다
// 새 카테고리(민박, 호텔 등)를 추가할 때는 PostCategory 에 값을 만들면서 알맞은 그룹만 지정하면 된다
public enum CategoryGroup {
    LODGING
}
