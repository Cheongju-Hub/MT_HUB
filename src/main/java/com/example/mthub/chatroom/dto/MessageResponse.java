package com.example.mthub.chatroom.dto;

import com.example.mthub.chatroom.entity.Message;
import lombok.Getter;

import java.time.LocalDateTime;

@Getter
public class MessageResponse {

    private final Long messageId;
    private final Long chatroomId;
    private final Long senderId;
    private final String senderName;
    private final String content;
    private final Boolean isRead;
    private final LocalDateTime createdAt;

    public MessageResponse(Message message) {
        this.messageId = message.getMessageId();
        this.chatroomId = message.getChatroom().getChatroomId();
        this.senderId = message.getSender().getUserId();
        this.senderName = message.getSender().getName();
        this.content = message.getContent();
        this.isRead = message.getIsRead();
        this.createdAt = message.getCreatedAt();
    }
}
