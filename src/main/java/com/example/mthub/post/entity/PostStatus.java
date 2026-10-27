package com.example.mthub.post.entity;

public enum PostStatus {
    RECRUITING, // 견적 모집 중
    CLOSED,     // 견적을 수락했거나 작성자가 마감함 (결제 전)
    COMPLETED   // 수락한 견적의 예약 결제까지 끝남
}
