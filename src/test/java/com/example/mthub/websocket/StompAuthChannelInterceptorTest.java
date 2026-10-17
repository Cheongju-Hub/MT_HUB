package com.example.mthub.websocket;

import com.example.mthub.auth.AccessTokenDenylist;
import com.example.mthub.auth.JwtProvider;
import com.example.mthub.chatroom.repository.ChatroomRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.messaging.Message;
import org.springframework.messaging.simp.stomp.StompCommand;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.messaging.support.MessageBuilder;
import org.springframework.messaging.support.MessageHeaderAccessor;

import java.security.Principal;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.BDDMockito.given;
import static org.mockito.Mockito.lenient;

// ✅ 소켓 프레임 단위 인증/권한 — 채팅방 구독은 참여자만, 허용되지 않은 주소로의 구독/전송은 거부
@ExtendWith(MockitoExtension.class)
class StompAuthChannelInterceptorTest {

    private static final String SECRET = "unit-test-secret-key-must-be-at-least-32-bytes-long";

    @Mock private ChatroomRepository chatroomRepository;

    private JwtProvider jwtProvider;
    private AccessTokenDenylist denylist;
    private StompAuthChannelInterceptor interceptor;

    @BeforeEach
    void setUp() {
        jwtProvider = new JwtProvider(SECRET, 60_000);
        denylist = new AccessTokenDenylist();
        interceptor = new StompAuthChannelInterceptor(jwtProvider, denylist, chatroomRepository);
        // 채팅방 7번의 참여자는 사용자 1번(게스트)과 2번(호스트)
        lenient().when(chatroomRepository.existsByIdAndParticipant(7L, 1L)).thenReturn(true);
        lenient().when(chatroomRepository.existsByIdAndParticipant(7L, 2L)).thenReturn(true);
        lenient().when(chatroomRepository.existsByIdAndParticipant(7L, 3L)).thenReturn(false);
    }

    private static Principal user(long id) {
        return () -> String.valueOf(id);
    }

    private static Message<byte[]> frame(StompCommand command, String destination, Principal user, String authorization) {
        StompHeaderAccessor accessor = StompHeaderAccessor.create(command);
        if (destination != null) accessor.setDestination(destination);
        if (user != null) accessor.setUser(user);
        if (authorization != null) accessor.addNativeHeader("Authorization", authorization);
        accessor.setLeaveMutable(true);
        return MessageBuilder.createMessage(new byte[0], accessor.getMessageHeaders());
    }

    // ---------- CONNECT ----------

    @Test
    void 유효한_토큰으로_연결하면_사용자가_정해진다() {
        Message<byte[]> connect = frame(StompCommand.CONNECT, null, null, "Bearer " + jwtProvider.generate(5L));

        interceptor.preSend(connect, null);

        Principal principal = MessageHeaderAccessor.getAccessor(connect, StompHeaderAccessor.class).getUser();
        assertThat(principal.getName()).isEqualTo("5");
    }

    @Test
    void 토큰이_없거나_잘못되었거나_로그아웃한_토큰은_연결할_수_없다() {
        assertThatThrownBy(() -> interceptor.preSend(frame(StompCommand.CONNECT, null, null, null), null))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> interceptor.preSend(frame(StompCommand.CONNECT, null, null, "Bearer garbage"), null))
                .isInstanceOf(IllegalArgumentException.class);

        String token = jwtProvider.generate(5L);
        JwtProvider.AccessClaims claims = jwtProvider.parse(token);
        denylist.deny(claims.jti(), claims.expiresAtMillis());
        assertThatThrownBy(() -> interceptor.preSend(frame(StompCommand.CONNECT, null, null, "Bearer " + token), null))
                .isInstanceOf(IllegalArgumentException.class);
    }

    // ---------- SUBSCRIBE ----------

    @Test
    void 채팅방_참여자는_그_방을_구독할_수_있다() {
        Message<byte[]> guest = frame(StompCommand.SUBSCRIBE, "/topic/chatrooms/7", user(1), null);
        Message<byte[]> host = frame(StompCommand.SUBSCRIBE, "/topic/chatrooms/7", user(2), null);

        assertThat(interceptor.preSend(guest, null)).isSameAs(guest);
        assertThat(interceptor.preSend(host, null)).isSameAs(host);
    }

    @Test
    void 채팅방_참여자가_아니면_그_방을_구독할_수_없다() {
        // 보고된 문제: 제3의 사용자가 남의 채팅방 메시지를 실시간으로 받을 수 있었다
        assertThatThrownBy(() -> interceptor.preSend(frame(StompCommand.SUBSCRIBE, "/topic/chatrooms/7", user(3), null), null))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("구독 권한");
    }

    @Test
    void 인증되지_않은_연결은_구독할_수_없다() {
        assertThatThrownBy(() -> interceptor.preSend(frame(StompCommand.SUBSCRIBE, "/topic/chatrooms/7", null, null), null))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("인증");
    }

    @Test
    void 내_개인_큐는_구독할_수_있다() {
        Message<byte[]> messages = frame(StompCommand.SUBSCRIBE, "/user/queue/messages", user(3), null);
        Message<byte[]> notifications = frame(StompCommand.SUBSCRIBE, "/user/queue/notifications", user(3), null);

        assertThat(interceptor.preSend(messages, null)).isSameAs(messages);
        assertThat(interceptor.preSend(notifications, null)).isSameAs(notifications);
    }

    @Test
    void 허용되지_않은_주소는_구독할_수_없다() {
        for (String destination : new String[]{"/topic/chatrooms/abc", "/topic/chatrooms/7/extra", "/topic/other", "/queue/messages", "/topic/**"}) {
            assertThatThrownBy(() -> interceptor.preSend(frame(StompCommand.SUBSCRIBE, destination, user(1), null), null))
                    .as(destination)
                    .isInstanceOf(IllegalArgumentException.class);
        }
    }

    // ---------- SEND ----------

    @Test
    void 채팅_메시지_전송_주소로만_보낼_수_있다() {
        Message<byte[]> send = frame(StompCommand.SEND, "/app/chatrooms/7/messages", user(1), null);

        assertThat(interceptor.preSend(send, null)).isSameAs(send);
    }

    @Test
    void 구독자에게_그대로_전달되는_topic_주소나_다른_주소로_직접_보낼_수_없다() {
        // /topic 으로 직접 SEND 하면 구독자에게 그대로 전달되어 메시지를 위조할 수 있다
        for (String destination : new String[]{"/topic/chatrooms/7", "/user/queue/messages", "/app/other"}) {
            assertThatThrownBy(() -> interceptor.preSend(frame(StompCommand.SEND, destination, user(1), null), null))
                    .as(destination)
                    .isInstanceOf(IllegalArgumentException.class);
        }
        assertThatThrownBy(() -> interceptor.preSend(frame(StompCommand.SEND, "/app/chatrooms/7/messages", null, null), null))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void 그_밖의_프레임은_그대로_통과한다() {
        Message<byte[]> disconnect = frame(StompCommand.DISCONNECT, null, null, null);

        assertThat(interceptor.preSend(disconnect, null)).isSameAs(disconnect);
    }
}
