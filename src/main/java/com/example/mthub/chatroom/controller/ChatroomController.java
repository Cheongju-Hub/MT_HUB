package com.example.mthub.chatroom.controller;

import com.example.mthub.chatroom.dto.ChatroomResponse;
import com.example.mthub.chatroom.dto.MessageCreateRequest;
import com.example.mthub.chatroom.dto.MessageResponse;
import com.example.mthub.chatroom.service.ChatroomService;
import com.example.mthub.common.ApiResponse;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/chatrooms")
@RequiredArgsConstructor
public class ChatroomController {

    private final ChatroomService chatroomService;

    @GetMapping
    public ResponseEntity<ApiResponse<List<ChatroomResponse>>> getChatrooms(
            @AuthenticationPrincipal Long userId) {
        return ResponseEntity.ok(ApiResponse.ok(chatroomService.getChatrooms(userId)));
    }

    @PostMapping("/{chatroomId}/messages")
    public ResponseEntity<ApiResponse<MessageResponse>> sendMessage(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long chatroomId,
            @Valid @RequestBody MessageCreateRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(chatroomService.sendMessage(userId, chatroomId, request)));
    }

    @GetMapping("/{chatroomId}/messages")
    public ResponseEntity<ApiResponse<List<MessageResponse>>> getMessages(
            @AuthenticationPrincipal Long userId,
            @PathVariable Long chatroomId) {
        return ResponseEntity.ok(ApiResponse.ok(chatroomService.getMessages(userId, chatroomId)));
    }
}
