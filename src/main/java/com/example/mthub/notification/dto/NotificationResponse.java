package com.example.mthub.notification.dto;

import com.example.mthub.notification.entity.Notification;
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

    public NotificationResponse(Notification notification) {
        this.notificationId = notification.getNotificationId();
        this.type = notification.getType();
        this.message = notification.getMessage();
        this.isRead = notification.getIsRead();
        this.createdAt = notification.getCreatedAt();
    }
}
