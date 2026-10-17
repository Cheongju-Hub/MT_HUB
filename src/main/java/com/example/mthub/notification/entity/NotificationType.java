package com.example.mthub.notification.entity;

public enum NotificationType {
    QUOTE_RECEIVED, QUOTE_ACCEPTED, QUOTE_REJECTED,
    MESSAGE_RECEIVED, RESERVATION_CONFIRMED, RESERVATION_CANCELLED,
    HOST_INTEREST_RECEIVED, // ✅ 추천 매칭 — 게스트가 추천매칭 결과에서 이 호스트를 선택해 알림을 보냄
    AI_PICK_REQUEST // ✅ AI 픽 — 게스트가 AI 픽 결과에서 이 호스트를 골라 요청 알림을 보냄
}
