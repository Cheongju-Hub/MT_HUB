package com.example.mthub.auth;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.jayway.jsonpath.JsonPath;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.annotation.Transactional;

import java.util.Map;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

// ✅ 액세스 토큰이 만료되면 401, 리프레시 토큰으로 새 토큰을 받으면 다시 사용할 수 있다 (유효시간을 1초로 줄여서 확인)
@SpringBootTest(properties = "jwt.access-expiration-ms=1000")
@AutoConfigureMockMvc
@Transactional
class AccessTokenExpiryIntegrationTest {

    @Autowired private MockMvc mockMvc;
    @Autowired private ObjectMapper objectMapper;

    @Test
    void 만료된_액세스_토큰은_401이고_리프레시_토큰으로_새_토큰을_받으면_다시_쓸_수_있다() throws Exception {
        String email = "expiry-" + System.nanoTime() + "@test.com";
        mockMvc.perform(post("/api/users/signup").contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of("email", email, "password", "password123", "name", "만료테스트"))))
                .andExpect(status().is2xxSuccessful());
        String login = mockMvc.perform(post("/api/users/login").contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of("email", email, "password", "password123"))))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        String access = JsonPath.read(login, "$.data.token");
        String refresh = JsonPath.read(login, "$.data.refreshToken");
        mockMvc.perform(get("/api/users/me").header("Authorization", "Bearer " + access)).andExpect(status().isOk());

        Thread.sleep(1_300); // 액세스 토큰 만료

        mockMvc.perform(get("/api/users/me").header("Authorization", "Bearer " + access)).andExpect(status().isUnauthorized());

        String refreshed = mockMvc.perform(post("/api/auth/refresh").contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of("refreshToken", refresh))))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        mockMvc.perform(get("/api/users/me").header("Authorization", "Bearer " + JsonPath.<String>read(refreshed, "$.data.token")))
                .andExpect(status().isOk());
    }
}
