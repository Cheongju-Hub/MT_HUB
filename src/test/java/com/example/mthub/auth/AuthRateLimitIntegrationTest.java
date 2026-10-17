package com.example.mthub.auth;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.RequestPostProcessor;
import org.springframework.transaction.annotation.Transactional;

import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

// ✅ IP 별 로그인, 가입, 토큰 갱신 호출 한도 — 한도를 작게 줄이고 켠 상태로 확인 (다른 테스트에서는 꺼 둠)
@SpringBootTest(properties = {
        "auth.rate-limit.enabled=true",
        "auth.rate-limit.login-per-minute=3",
        "auth.rate-limit.signup-per-hour=2",
        "auth.rate-limit.refresh-per-minute=2"})
@AutoConfigureMockMvc
@Transactional
class AuthRateLimitIntegrationTest {

    @Autowired private MockMvc mockMvc;
    @Autowired private ObjectMapper objectMapper;

    private static RequestPostProcessor ip(String address) {
        return request -> {
            request.setRemoteAddr(address);
            return request;
        };
    }

    private String body(Object value) throws Exception {
        return objectMapper.writeValueAsString(value);
    }

    @Test
    void 같은_IP에서_로그인을_한도보다_많이_시도하면_429를_준다() throws Exception {
        String ip = "10.1.1.1";
        for (int i = 0; i < 3; i++) {
            mockMvc.perform(post("/api/users/login").with(ip(ip)).contentType(MediaType.APPLICATION_JSON)
                            .content(body(Map.of("email", "limit" + i + "@test.com", "password", "x"))))
                    .andExpect(status().isUnauthorized()); // 한도 안에서는 정상 처리 (로그인 실패 응답)
        }

        String response = mockMvc.perform(post("/api/users/login").with(ip(ip)).contentType(MediaType.APPLICATION_JSON)
                        .content(body(Map.of("email", "limit9@test.com", "password", "x"))))
                .andExpect(status().isTooManyRequests())
                .andReturn().getResponse().getContentAsString();

        assertThat(response).contains("너무 많아요");
    }

    @Test
    void 한도는_IP마다_따로_센다() throws Exception {
        for (int i = 0; i < 3; i++) {
            mockMvc.perform(post("/api/users/login").with(ip("10.2.2.2")).contentType(MediaType.APPLICATION_JSON)
                    .content(body(Map.of("email", "a" + i + "@test.com", "password", "x"))));
        }
        mockMvc.perform(post("/api/users/login").with(ip("10.2.2.2")).contentType(MediaType.APPLICATION_JSON)
                        .content(body(Map.of("email", "a9@test.com", "password", "x"))))
                .andExpect(status().isTooManyRequests());

        // 다른 IP 는 영향을 받지 않는다
        mockMvc.perform(post("/api/users/login").with(ip("10.3.3.3")).contentType(MediaType.APPLICATION_JSON)
                        .content(body(Map.of("email", "b@test.com", "password", "x"))))
                .andExpect(status().isUnauthorized());
    }

    @Test
    void 가입도_IP별_한도가_있다() throws Exception {
        for (int i = 0; i < 2; i++) {
            mockMvc.perform(post("/api/users/signup").with(ip("10.4.4.4")).contentType(MediaType.APPLICATION_JSON)
                            .content(body(Map.of("email", "rl-" + System.nanoTime() + "@test.com", "password", "password123", "name", "n"))))
                    .andExpect(status().is2xxSuccessful());
        }

        mockMvc.perform(post("/api/users/signup").with(ip("10.4.4.4")).contentType(MediaType.APPLICATION_JSON)
                        .content(body(Map.of("email", "rl-" + System.nanoTime() + "@test.com", "password", "password123", "name", "n"))))
                .andExpect(status().isTooManyRequests());
    }

    @Test
    void 토큰_갱신에도_IP별_한도가_있다() throws Exception {
        for (int i = 0; i < 2; i++) {
            mockMvc.perform(post("/api/auth/refresh").with(ip("10.5.5.5")).contentType(MediaType.APPLICATION_JSON)
                            .content(body(Map.of("refreshToken", "invalid-" + i))))
                    .andExpect(status().isUnauthorized());
        }

        mockMvc.perform(post("/api/auth/refresh").with(ip("10.5.5.5")).contentType(MediaType.APPLICATION_JSON)
                        .content(body(Map.of("refreshToken", "invalid-9"))))
                .andExpect(status().isTooManyRequests());
    }

    @Test
    void 인증_경로가_아닌_API는_이_한도의_영향을_받지_않는다() throws Exception {
        for (int i = 0; i < 10; i++) {
            // 토큰이 없어 401 이지 429 가 아니다
            mockMvc.perform(get("/api/services").with(ip("10.6.6.6"))).andExpect(status().isUnauthorized());
        }
    }
}
