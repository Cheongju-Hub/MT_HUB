package com.example.mthub.chatroom.dto;

import com.example.mthub.chatroom.entity.Chatroom;
import lombok.Getter;

import java.time.LocalDateTime;

@Getter
public class ChatroomResponse {

    private final Long chatroomId;
    private final Long postId;
    private final String postTitle;
    private final Long quoteId;
    private final Long guestId;
    private final String guestName;
    private final Long hostId;
    private final String hostName;
    private final LocalDateTime createdAt;

    public ChatroomResponse(Chatroom chatroom) {
        this.chatroomId = chatroom.getChatroomId();
        this.postId = chatroom.getPost().getPostId();
        this.postTitle = chatroom.getPost().getTitle();
        this.quoteId = chatroom.getQuote().getQuoteId();
        this.guestId = chatroom.getGuest().getUserId();
        this.guestName = chatroom.getGuest().getName();
        this.hostId = chatroom.getHost().getUserId();
        this.hostName = chatroom.getHost().getName();
        this.createdAt = chatroom.getCreatedAt();
    }
}
