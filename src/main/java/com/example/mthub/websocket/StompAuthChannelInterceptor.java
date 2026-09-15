package com.example.mthub.websocket;

import com.example.mthub.auth.JwtProvider;
import lombok.RequiredArgsConstructor;
import org.springframework.messaging.Message;
import org.springframework.messaging.MessageChannel;
import org.springframework.messaging.simp.stomp.StompCommand;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.messaging.support.ChannelInterceptor;
import org.springframework.messaging.support.MessageHeaderAccessor;
import org.springframework.stereotype.Component;
import org.springframework.util.StringUtils;

import java.security.Principal;

// ✅ STOMP CONNECT 프레임의 Authorization 헤더로 JWT 인증 — HTTP 핸드셰이크가 아니라
// STOMP 프로토콜 레벨에서 인증하므로 SecurityConfig의 /ws-chat 핸드셰이크 자체는 permitAll
@Component
@RequiredArgsConstructor
public class StompAuthChannelInterceptor implements ChannelInterceptor {

    private final JwtProvider jwtProvider;

    @Override
    public Message<?> preSend(Message<?> message, MessageChannel channel) {
        StompHeaderAccessor accessor = MessageHeaderAccessor.getAccessor(message, StompHeaderAccessor.class);

        if (accessor != null && StompCommand.CONNECT.equals(accessor.getCommand())) {
            String token = resolveToken(accessor.getFirstNativeHeader("Authorization"));
            if (!StringUtils.hasText(token) || !jwtProvider.isValid(token)) {
                throw new IllegalArgumentException("유효하지 않은 인증 토큰입니다.");
            }
            Long userId = jwtProvider.extractUserId(token);
            accessor.setUser((Principal) () -> String.valueOf(userId));
        }

        return message;
    }

    private String resolveToken(String bearer) {
        if (StringUtils.hasText(bearer) && bearer.startsWith("Bearer ")) {
            return bearer.substring(7);
        }
        return bearer; // 순수 토큰만 보낸 경우도 허용
    }
}
