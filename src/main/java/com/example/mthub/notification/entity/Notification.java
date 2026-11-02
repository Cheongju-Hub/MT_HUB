package com.example.mthub.notification.entity;

import com.example.mthub.common.BaseEntity;
import com.example.mthub.user.entity.User;
import jakarta.persistence.*;
import lombok.*;

@Entity
@Table(name = "notifications")
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Builder
@AllArgsConstructor
public class Notification extends BaseEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long notificationId;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "user_id", nullable = false)
    private User user;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 30)
    private NotificationType type;

    @Column(nullable = false, length = 500)
    private String message;

    @Column(nullable = false)
    private Boolean isRead;

    // 알림을 눌렀을 때 이동할 대상 (이동할 화면이 없으면 둘 다 null)
    @Enumerated(EnumType.STRING)
    @Column(name = "target_type", length = 20)
    private NotificationTarget targetType;

    @Column(name = "target_id")
    private Long targetId;

    public void markAsRead() {
        this.isRead = true;
    }
}
