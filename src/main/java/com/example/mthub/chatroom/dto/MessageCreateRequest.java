package com.example.mthub.chatroom.dto;

import jakarta.validation.constraints.NotBlank;
import lombok.Getter;

@Getter
public class MessageCreateRequest {

    @NotBlank(message = "메시지 내용은 필수입니다.")
    private String content;
}
