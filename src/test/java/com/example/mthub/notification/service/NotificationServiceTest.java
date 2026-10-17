package com.example.mthub.notification.service;

import com.example.mthub.notification.dto.NotificationResponse;
import com.example.mthub.notification.entity.Notification;
import com.example.mthub.notification.entity.NotificationType;
import com.example.mthub.notification.repository.NotificationRepository;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.messaging.simp.SimpMessagingTemplate;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.BDDMockito.given;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;

@ExtendWith(MockitoExtension.class)
class NotificationServiceTest {

    @Mock private NotificationRepository notificationRepository;
    @Mock private UserRepository userRepository;
    @Mock private SimpMessagingTemplate messagingTemplate;

    @InjectMocks
    private NotificationService notificationService;

    @Test
    void 알림을_저장하고_개인_큐로_실시간_전송한다() {
        User host = User.builder().userId(7L).name("호스트").email("h@test.com").password("x").notificationsEnabled(true).build();
        given(notificationRepository.save(any(Notification.class))).willAnswer(i -> i.getArgument(0));

        boolean sent = notificationService.send(host, NotificationType.AI_PICK_REQUEST, "요청이 도착했어요");

        assertThat(sent).isTrue();
        ArgumentCaptor<Object> payload = ArgumentCaptor.forClass(Object.class);
        verify(messagingTemplate).convertAndSendToUser(eq("7"), eq("/queue/notifications"), payload.capture());
        NotificationResponse response = (NotificationResponse) payload.getValue();
        assertThat(response.getType()).isEqualTo(NotificationType.AI_PICK_REQUEST);
        assertThat(response.getMessage()).isEqualTo("요청이 도착했어요");
    }

    @Test
    void 알림을_꺼둔_사용자에게는_저장도_전송도_하지_않는다() {
        User user = User.builder().userId(8L).name("꺼둠").email("o@test.com").password("x").notificationsEnabled(false).build();

        boolean sent = notificationService.send(user, NotificationType.AI_PICK_REQUEST, "요청");

        assertThat(sent).isFalse();
        verify(notificationRepository, never()).save(any());
        verify(messagingTemplate, never()).convertAndSendToUser(any(), any(), any(Object.class));
    }
}
