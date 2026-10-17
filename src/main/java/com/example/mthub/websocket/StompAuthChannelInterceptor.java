package com.example.mthub.websocket;

import com.example.mthub.auth.AccessTokenDenylist;
import com.example.mthub.auth.JwtProvider;
import com.example.mthub.chatroom.repository.ChatroomRepository;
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
import java.util.regex.Matcher;
import java.util.regex.Pattern;

// ✅ STOMP 프레임 단위 인증과 권한 확인 — HTTP 핸드셰이크가 아니라 STOMP 프로토콜 레벨에서 하므로
// SecurityConfig의 /ws-chat 핸드셰이크 자체는 permitAll
//  - CONNECT: Authorization 헤더의 JWT 를 검증한다 (로그아웃한 토큰은 거부)
//  - SUBSCRIBE: 허용된 주소만 구독할 수 있다. 채팅방(/topic/chatrooms/{id})은 그 방의 참여자만 구독할 수 있다
//  - SEND: 채팅 메시지 전송 주소(/app/chatrooms/{id}/messages)만 허용한다. /topic 으로 직접 보내면 구독자에게 그대로 전달되므로 막는다
@Component
@RequiredArgsConstructor
public class StompAuthChannelInterceptor implements ChannelInterceptor {

    private static final Pattern CHATROOM_TOPIC = Pattern.compile("^/topic/chatrooms/(\\d+)$");
    private static final Pattern CHAT_SEND = Pattern.compile("^/app/chatrooms/\\d+/messages$");

    private final JwtProvider jwtProvider;
    private final AccessTokenDenylist denylist;
    private final ChatroomRepository chatroomRepository;

    @Override
    public Message<?> preSend(Message<?> message, MessageChannel channel) {
        StompHeaderAccessor accessor = MessageHeaderAccessor.getAccessor(message, StompHeaderAccessor.class);
        if (accessor == null || accessor.getCommand() == null) {
            return message;
        }

        StompCommand command = accessor.getCommand();
        if (StompCommand.CONNECT.equals(command)) {
            authenticate(accessor);
        } else if (StompCommand.SUBSCRIBE.equals(command)) {
            authorizeSubscribe(accessor);
        } else if (StompCommand.SEND.equals(command)) {
            authorizeSend(accessor);
        }
        return message;
    }

    private void authenticate(StompHeaderAccessor accessor) {
        String token = resolveToken(accessor.getFirstNativeHeader("Authorization"));
        if (!StringUtils.hasText(token)) {
            throw new IllegalArgumentException("유효하지 않은 인증 토큰입니다.");
        }
        JwtProvider.AccessClaims claims;
        try {
            claims = jwtProvider.parse(token);
        } catch (Exception e) {
            throw new IllegalArgumentException("유효하지 않은 인증 토큰입니다.");
        }
        if (denylist.isDenied(claims.jti())) {
            throw new IllegalArgumentException("유효하지 않은 인증 토큰입니다.");
        }
        accessor.setUser((Principal) () -> String.valueOf(claims.userId()));
    }

    private void authorizeSubscribe(StompHeaderAccessor accessor) {
        Long userId = requireUserId(accessor);
        String destination = accessor.getDestination();
        if (destination == null) {
            throw new IllegalArgumentException("구독할 수 없는 주소입니다.");
        }

        // 내 개인 큐(채팅 목록 갱신, 알림)는 스프링이 로그인한 사용자 세션에만 연결해 주므로 누구나 구독해도 남의 것을 받지 못한다
        if (destination.equals("/user/queue/messages") || destination.equals("/user/queue/notifications")) {
            return;
        }

        Matcher room = CHATROOM_TOPIC.matcher(destination);
        if (room.matches() && chatroomRepository.existsByIdAndParticipant(Long.parseLong(room.group(1)), userId)) {
            return;
        }
        throw new IllegalArgumentException("구독 권한이 없는 주소입니다.");
    }

    private void authorizeSend(StompHeaderAccessor accessor) {
        requireUserId(accessor);
        String destination = accessor.getDestination();
        if (destination == null || !CHAT_SEND.matcher(destination).matches()) {
            throw new IllegalArgumentException("보낼 수 없는 주소입니다.");
        }
    }

    // CONNECT 에서 인증하지 않은 연결은 어떤 요청도 할 수 없다
    private Long requireUserId(StompHeaderAccessor accessor) {
        Principal user = accessor.getUser();
        if (user == null) {
            throw new IllegalArgumentException("인증이 필요합니다.");
        }
        return Long.parseLong(user.getName());
    }

    private String resolveToken(String bearer) {
        if (StringUtils.hasText(bearer) && bearer.startsWith("Bearer ")) {
            return bearer.substring(7);
        }
        return bearer; // 순수 토큰만 보낸 경우도 허용
    }
}
