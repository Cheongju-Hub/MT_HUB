package com.example.mthub.auth;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.jayway.jsonpath.JsonPath;
import jakarta.persistence.EntityManager;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.annotation.Transactional;

import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

// ✅ 토큰 발급, 갱신(회전), 재사용 감지, 로그아웃, 비밀번호 변경 후 폐기, 로그인 실패 제한을 HTTP 부터 DB 까지 확인
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class AuthIntegrationTest {

    private static final String PASSWORD = "password123";

    @Autowired private MockMvc mockMvc;
    @Autowired private ObjectMapper objectMapper;
    @Autowired private EntityManager entityManager;

    // ---------- 발급 ----------

    @Test
    void 로그인하면_액세스_토큰과_리프레시_토큰과_유효시간을_준다() throws Exception {
        String email = signup();

        String body = login(email, PASSWORD);

        assertThat(JsonPath.<String>read(body, "$.data.token")).isNotBlank();
        assertThat(JsonPath.<String>read(body, "$.data.refreshToken")).hasSizeGreaterThanOrEqualTo(40);
        assertThat(JsonPath.<Integer>read(body, "$.data.expiresIn")).isEqualTo(1800); // 액세스 토큰 30분
    }

    @Test
    void 리프레시_토큰_원문은_저장하지_않고_해시만_저장한다() throws Exception {
        String refresh = JsonPath.read(login(signup(), PASSWORD), "$.data.refreshToken");
        flush();

        Number storedPlain = (Number) entityManager.createNativeQuery(
                "SELECT COUNT(*) FROM refresh_tokens WHERE token_hash = ?1").setParameter(1, refresh).getSingleResult();
        Number storedHash = (Number) entityManager.createNativeQuery(
                "SELECT COUNT(*) FROM refresh_tokens WHERE token_hash = ?1")
                .setParameter(1, AuthService.hash(refresh)).getSingleResult();

        assertThat(storedPlain.intValue()).isZero();
        assertThat(storedHash.intValue()).isEqualTo(1);
    }

    // ---------- 갱신(회전) ----------

    @Test
    void 리프레시_토큰으로_새_토큰을_받고_쓴_토큰은_다시_쓸_수_없다() throws Exception {
        String login = login(signup(), PASSWORD);
        String refresh1 = JsonPath.read(login, "$.data.refreshToken");

        String refreshed = refresh(refresh1, 200);
        String access2 = JsonPath.read(refreshed, "$.data.token");
        String refresh2 = JsonPath.read(refreshed, "$.data.refreshToken");

        assertThat(refresh2).isNotEqualTo(refresh1);
        mockMvc.perform(get("/api/users/me").header("Authorization", "Bearer " + access2)).andExpect(status().isOk());
        refresh(refresh1, 401); // 교체된 토큰은 거부
        refresh(refresh2, 200); // 새 토큰은 계속 쓸 수 있다
    }

    @Test
    void 교체된_토큰이_시간이_지난_뒤_다시_오면_탈취로_보고_로그인_묶음_전체를_폐기한다() throws Exception {
        String refresh1 = JsonPath.read(login(signup(), PASSWORD), "$.data.refreshToken");
        String refresh2 = JsonPath.read(refresh(refresh1, 200), "$.data.refreshToken");

        // 교체된 지 1분이 지난 토큰(refresh1)을 누군가 다시 쓴다
        flush();
        entityManager.createNativeQuery("UPDATE refresh_tokens SET revoked_at = now() - interval '1 minute' WHERE token_hash = ?1")
                .setParameter(1, AuthService.hash(refresh1)).executeUpdate();
        entityManager.clear();

        refresh(refresh1, 401);
        refresh(refresh2, 401); // 정상 사용자의 새 토큰까지 함께 폐기 — 다시 로그인해야 한다
    }

    @Test
    void 방금_교체된_토큰이_바로_다시_오면_동시_요청으로_보고_거부만_하고_묶음은_유지한다() throws Exception {
        String refresh1 = JsonPath.read(login(signup(), PASSWORD), "$.data.refreshToken");
        String refresh2 = JsonPath.read(refresh(refresh1, 200), "$.data.refreshToken");

        refresh(refresh1, 401); // 거의 동시에 온 같은 토큰 요청 — 거부

        refresh(refresh2, 200); // 정상 사용자의 새 토큰은 그대로 쓸 수 있다
    }

    @Test
    void 없는_리프레시_토큰과_빈_값은_거부한다() throws Exception {
        refresh("this-token-does-not-exist", 401);
        mockMvc.perform(post("/api/auth/refresh").contentType(MediaType.APPLICATION_JSON).content(json(Map.of("refreshToken", ""))))
                .andExpect(status().isBadRequest());
    }

    // ---------- 로그아웃 ----------

    @Test
    void 로그아웃하면_리프레시_토큰이_폐기되고_쓰던_액세스_토큰도_바로_막힌다() throws Exception {
        String login = login(signup(), PASSWORD);
        String access = JsonPath.read(login, "$.data.token");
        String refresh = JsonPath.read(login, "$.data.refreshToken");
        mockMvc.perform(get("/api/users/me").header("Authorization", "Bearer " + access)).andExpect(status().isOk());

        mockMvc.perform(post("/api/auth/logout").header("Authorization", "Bearer " + access)
                        .contentType(MediaType.APPLICATION_JSON).content(json(Map.of("refreshToken", refresh))))
                .andExpect(status().isOk());

        mockMvc.perform(get("/api/users/me").header("Authorization", "Bearer " + access)).andExpect(status().isUnauthorized());
        refresh(refresh, 401);
    }

    @Test
    void 로그아웃은_토큰이_없거나_이미_로그아웃된_상태여도_성공으로_응답한다() throws Exception {
        mockMvc.perform(post("/api/auth/logout")).andExpect(status().isOk());
        mockMvc.perform(post("/api/auth/logout").contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("refreshToken", "already-gone"))))
                .andExpect(status().isOk());
    }

    // ---------- 비밀번호 변경 ----------

    @Test
    void 비밀번호를_바꾸면_다른_기기의_로그인은_끊기고_지금_기기는_새_토큰으로_계속_쓴다() throws Exception {
        String email = signup();
        String phone = login(email, PASSWORD);   // 다른 기기
        String laptop = login(email, PASSWORD);  // 지금 기기
        String laptopAccess = JsonPath.read(laptop, "$.data.token");
        String phoneRefresh = JsonPath.read(phone, "$.data.refreshToken");
        String laptopRefresh = JsonPath.read(laptop, "$.data.refreshToken");

        String changed = mockMvc.perform(patch("/api/users/me/password").header("Authorization", "Bearer " + laptopAccess)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("currentPassword", PASSWORD, "newPassword", "newpassword456"))))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();

        String newRefresh = JsonPath.read(changed, "$.data.refreshToken");
        assertThat(JsonPath.<String>read(changed, "$.data.token")).isNotBlank();
        refresh(phoneRefresh, 401);   // 다른 기기는 새 토큰을 못 받는다
        refresh(laptopRefresh, 401);  // 변경 전 토큰도 폐기
        refresh(newRefresh, 200);     // 변경 응답으로 받은 새 토큰은 사용 가능
        loginExpecting(email, PASSWORD, 401);
        loginExpecting(email, "newpassword456", 200);
    }

    // ---------- 로그인 오류, 실패 제한 ----------

    @Test
    void 없는_이메일과_틀린_비밀번호는_같은_응답이라_가입_여부를_알_수_없다() throws Exception {
        String email = signup();

        String wrongPassword = loginExpecting(email, "wrong-password", 401);
        String unknownEmail = loginExpecting("nobody-" + System.nanoTime() + "@test.com", "wrong-password", 401);

        assertThat(JsonPath.<String>read(wrongPassword, "$.message")).isEqualTo(JsonPath.<String>read(unknownEmail, "$.message"));
        assertThat(JsonPath.<String>read(wrongPassword, "$.message")).contains("이메일 또는 비밀번호");
    }

    @Test
    void 한_계정에서_로그인에_다섯_번_실패하면_맞는_비밀번호도_잠시_막고_성공하면_횟수가_초기화된다() throws Exception {
        String locked = signup();
        for (int i = 0; i < 5; i++) {
            loginExpecting(locked, "wrong-password", 401);
        }
        String body = loginExpecting(locked, PASSWORD, 429); // 맞는 비밀번호여도 잠긴 동안은 거부
        assertThat(JsonPath.<String>read(body, "$.message")).contains("너무 많아요");

        // 4번 실패 후 성공하면 횟수가 초기화되어, 이후 실패가 다시 처음부터 세어진다
        String resets = signup();
        for (int i = 0; i < 4; i++) {
            loginExpecting(resets, "wrong-password", 401);
        }
        loginExpecting(resets, PASSWORD, 200);
        for (int i = 0; i < 4; i++) {
            loginExpecting(resets, "wrong-password", 401);
        }
        loginExpecting(resets, PASSWORD, 200);
    }

    @Test
    void 가입되지_않은_이메일도_같은_방식으로_잠가서_응답으로_가입_여부를_알_수_없다() throws Exception {
        String ghost = "ghost-" + System.nanoTime() + "@test.com";
        for (int i = 0; i < 5; i++) {
            loginExpecting(ghost, "wrong-password", 401);
        }

        loginExpecting(ghost, "wrong-password", 429);
    }

    // ---------- helpers ----------

    private String signup() throws Exception {
        String email = "auth-" + System.nanoTime() + "@test.com";
        mockMvc.perform(post("/api/users/signup").contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("email", email, "password", PASSWORD, "name", "인증테스트"))))
                .andExpect(status().is2xxSuccessful());
        return email;
    }

    private String login(String email, String password) throws Exception {
        return loginExpecting(email, password, 200);
    }

    private String loginExpecting(String email, String password, int expectedStatus) throws Exception {
        return mockMvc.perform(post("/api/users/login").contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("email", email, "password", password))))
                .andExpect(status().is(expectedStatus))
                .andReturn().getResponse().getContentAsString();
    }

    private String refresh(String refreshToken, int expectedStatus) throws Exception {
        return mockMvc.perform(post("/api/auth/refresh").contentType(MediaType.APPLICATION_JSON)
                        .content(json(Map.of("refreshToken", refreshToken))))
                .andExpect(status().is(expectedStatus))
                .andReturn().getResponse().getContentAsString();
    }

    private void flush() {
        entityManager.flush();
    }

    private String json(Object value) throws Exception {
        return objectMapper.writeValueAsString(value);
    }
}
