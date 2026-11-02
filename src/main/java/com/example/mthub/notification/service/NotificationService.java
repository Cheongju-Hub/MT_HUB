package com.example.mthub.notification.service;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.notification.dto.NotificationResponse;
import com.example.mthub.notification.entity.Notification;
import com.example.mthub.notification.entity.NotificationTarget;
import com.example.mthub.notification.entity.NotificationType;
import com.example.mthub.notification.repository.NotificationRepository;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import java.util.List;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class NotificationService {

    private final NotificationRepository notificationRepository;
    private final UserRepository userRepository;
    private final SimpMessagingTemplate messagingTemplate;

    public List<NotificationResponse> getNotifications(Long userId) {
        return notificationRepository.findByUser_UserIdOrderByCreatedAtDesc(userId).stream()
                .map(NotificationResponse::new)
                .toList();
    }

    @Transactional
    public void markAsRead(Long userId, Long notificationId) {
        Notification notification = notificationRepository.findById(notificationId)
                .orElseThrow(() -> new CustomException(ErrorCode.NOT_FOUND));
        if (!notification.getUser().getUserId().equals(userId)) {
            throw new CustomException(ErrorCode.FORBIDDEN);
        }
        notification.markAsRead();
    }

    /** 알림을 저장하고 실시간(/user/queue/notifications)으로도 보낸다. 수신을 꺼둔 사용자라 보내지 않았으면 false */
    @Transactional
    public boolean send(User user, NotificationType type, String message) {
        return send(user, type, message, null, null);
    }

    /** 눌렀을 때 이동할 대상(요청글, 예약, 채팅방, 서비스)을 함께 담아 보낸다 — 이동할 곳이 없으면 위의 3개짜리 send 를 쓴다 */
    @Transactional
    public boolean send(User user, NotificationType type, String message, NotificationTarget targetType, Long targetId) {
        if (Boolean.FALSE.equals(user.getNotificationsEnabled())) {
            return false; // 알림 수신을 꺼둔 사용자에게는 알림을 만들지 않음
        }
        Notification notification = Notification.builder()
                .user(user)
                .type(type)
                .message(message)
                .isRead(false)
                .targetType(targetType)
                .targetId(targetId)
                .build();
        Notification saved = notificationRepository.save(notification);

        // ✅ 앱을 켜 둔 사용자에게 바로 배너가 뜨도록 개인 큐로 전송 (소켓이 없어도 프론트가 주기적으로 목록을 조회함)
        // 커밋 전에 보내면 받자마자 목록을 다시 조회한 클라이언트가 알림을 못 볼 수 있어서 커밋 후에 전송
        NotificationResponse payload = new NotificationResponse(saved);
        String destinationUser = user.getUserId().toString();
        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
                @Override
                public void afterCommit() {
                    messagingTemplate.convertAndSendToUser(destinationUser, "/queue/notifications", payload);
                }
            });
        } else {
            messagingTemplate.convertAndSendToUser(destinationUser, "/queue/notifications", payload);
        }
        return true;
    }
}
