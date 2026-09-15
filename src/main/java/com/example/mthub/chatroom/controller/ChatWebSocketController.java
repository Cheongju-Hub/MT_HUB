package com.example.mthub.chatroom.controller;

import com.example.mthub.chatroom.dto.MessageCreateRequest;
import com.example.mthub.chatroom.service.ChatroomService;
import lombok.RequiredArgsConstructor;
import org.springframework.messaging.handler.annotation.DestinationVariable;
import org.springframework.messaging.handler.annotation.MessageMapping;
import org.springframework.stereotype.Controller;

import java.security.Principal;

// ✅ 실시간 채팅 — STOMP로 메시지를 보내면 ChatroomService가 저장 후 구독자에게 브로드캐스트
// (REST POST /api/chatrooms/{id}/messages 도 동일 서비스를 거치므로 두 경로 모두 실시간 반영됨)
@Controller
@RequiredArgsConstructor
public class ChatWebSocketController {

    private final ChatroomService chatroomService;

    @MessageMapping("/chatrooms/{chatroomId}/messages")
    public void sendMessage(@DestinationVariable Long chatroomId,
                             MessageCreateRequest request,
                             Principal principal) {
        Long senderId = Long.parseLong(principal.getName());
        chatroomService.sendMessage(senderId, chatroomId, request);
    }
}
