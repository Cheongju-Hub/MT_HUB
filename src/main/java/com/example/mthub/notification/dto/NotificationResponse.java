package com.example.mthub.notification.dto;

import com.example.mthub.notification.entity.Notification;
import com.example.mthub.notification.entity.NotificationTarget;
import com.example.mthub.notification.entity.NotificationType;
import lombok.Getter;

import java.time.LocalDateTime;

@Getter
public class NotificationResponse {

    private final Long notificationId;
    private final NotificationType type;
    private final String message;
    private final Boolean isRead;
    private final LocalDateTime createdAt;
    private final NotificationTarget targetType; // 이동할 화면 종류 (POST/RESERVATION/CHAT_ROOM/SERVICE), 없으면 null
    private final Long targetId;                 // 이동할 대상 번호, 없으면 null

    public NotificationResponse(Notification notification) {
        this.notificationId = notification.getNotificationId();
        this.type = notification.getType();
        this.message = notification.getMessage();
        this.isRead = notification.getIsRead();
        this.createdAt = notification.getCreatedAt();
        this.targetType = notification.getTargetType();
        this.targetId = notification.getTargetId();
    }
}
