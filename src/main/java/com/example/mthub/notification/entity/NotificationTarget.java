package com.example.mthub.notification.entity;

/** 알림을 눌렀을 때 이동할 화면의 종류 — targetId 가 가리키는 대상 */
public enum NotificationTarget {
    POST,         // 요청글 상세 (targetId = postId)
    RESERVATION,  // 예약 내역 (targetId = reservationId)
    CHAT_ROOM,    // 채팅방 (targetId = chatroomId)
    SERVICE       // 서비스 상세 (targetId = serviceId)
}
