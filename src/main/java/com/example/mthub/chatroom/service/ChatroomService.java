package com.example.mthub.chatroom.service;

import com.example.mthub.chatroom.dto.ChatroomResponse;
import com.example.mthub.chatroom.dto.MessageCreateRequest;
import com.example.mthub.chatroom.dto.MessageResponse;
import com.example.mthub.chatroom.entity.Chatroom;
import com.example.mthub.chatroom.entity.Message;
import com.example.mthub.chatroom.repository.ChatroomRepository;
import com.example.mthub.chatroom.repository.MessageRepository;
import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.notification.entity.NotificationTarget;
import com.example.mthub.notification.entity.NotificationType;
import com.example.mthub.notification.service.NotificationService;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class ChatroomService {

    private final ChatroomRepository chatroomRepository;
    private final MessageRepository messageRepository;
    private final UserRepository userRepository;
    private final NotificationService notificationService;
    private final SimpMessagingTemplate messagingTemplate;

    public List<ChatroomResponse> getChatrooms(Long userId) {
        return chatroomRepository.findByGuest_UserIdOrHost_UserId(userId, userId).stream()
                .map(ChatroomResponse::new)
                .toList();
    }

    @Transactional
    public MessageResponse sendMessage(Long senderId, Long chatroomId, MessageCreateRequest request) {
        Chatroom chatroom = chatroomRepository.findById(chatroomId)
                .orElseThrow(() -> new CustomException(ErrorCode.CHATROOM_NOT_FOUND));

        if (!isParticipant(chatroom, senderId)) {
            throw new CustomException(ErrorCode.CHATROOM_NOT_PARTICIPANT);
        }

        User sender = userRepository.findById(senderId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));

        Message message = Message.builder()
                .chatroom(chatroom)
                .sender(sender)
                .content(request.getContent())
                .isRead(false)
                .build();

        MessageResponse response = new MessageResponse(messageRepository.save(message));

        // ✅ 채팅방 구독자(방을 열어둔 사람)에게 실시간 브로드캐스트 — REST/WS 어느 경로로 보내도 동일하게 반영
        messagingTemplate.convertAndSend("/topic/chatrooms/" + chatroomId, response);

        // ✅ 채팅 목록 화면 실시간 갱신용 — 참여자 개인 큐로 전송 (방을 안 열어봐도 미리보기 갱신)
        messagingTemplate.convertAndSendToUser(
                chatroom.getGuest().getUserId().toString(), "/queue/messages", response);
        messagingTemplate.convertAndSendToUser(
                chatroom.getHost().getUserId().toString(), "/queue/messages", response);

        // 상대방에게 알림 발송
        User receiver = chatroom.getGuest().getUserId().equals(senderId)
                ? chatroom.getHost()
                : chatroom.getGuest();
        notificationService.send(receiver, NotificationType.MESSAGE_RECEIVED,
                sender.getName() + "님이 메시지를 보냈습니다: " + truncate(request.getContent(), 30),
                NotificationTarget.CHAT_ROOM, chatroomId);

        return response;
    }

    private String truncate(String text, int maxLength) {
        return text.length() <= maxLength ? text : text.substring(0, maxLength) + "...";
    }

    public List<MessageResponse> getMessages(Long userId, Long chatroomId) {
        Chatroom chatroom = chatroomRepository.findById(chatroomId)
                .orElseThrow(() -> new CustomException(ErrorCode.CHATROOM_NOT_FOUND));

        if (!isParticipant(chatroom, userId)) {
            throw new CustomException(ErrorCode.CHATROOM_NOT_PARTICIPANT);
        }

        return messageRepository.findByChatroom_ChatroomIdOrderByCreatedAtAsc(chatroomId).stream()
                .map(MessageResponse::new)
                .toList();
    }

    private boolean isParticipant(Chatroom chatroom, Long userId) {
        return chatroom.getGuest().getUserId().equals(userId)
                || chatroom.getHost().getUserId().equals(userId);
    }
}
