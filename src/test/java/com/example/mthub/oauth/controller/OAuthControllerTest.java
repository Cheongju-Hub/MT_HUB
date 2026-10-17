package com.example.mthub.oauth.controller;

import com.example.mthub.auth.dto.TokenResponse;
import com.example.mthub.oauth.service.OAuthService;
import com.example.mthub.user.dto.LoginResponse;
import com.example.mthub.user.entity.User;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.test.util.ReflectionTestUtils;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.BDDMockito.given;

// ✅ 소셜 로그인 결과(토큰)는 설정한 프론트 주소로만 전달하고, 외부에서 온 값은 스크립트/HTML 로 해석되지 않게 막는다
@ExtendWith(MockitoExtension.class)
class OAuthControllerTest {

    @Mock private OAuthService oAuthService;

    private OAuthController controller;

    @BeforeEach
    void setUp() {
        controller = new OAuthController(oAuthService, new ObjectMapper());
    }

    private LoginResponse loginAs(String name) {
        User user = User.builder().userId(9L).name(name).email("k@test.com").password("x").build();
        return new LoginResponse(user, new TokenResponse("access-token-value", "refresh-token-value", 1800));
    }

    @Test
    void 설정한_프론트_주소로만_결과를_전달한다() {
        ReflectionTestUtils.setField(controller, "frontendOrigins", "https://spacehub.example.com, http://localhost:5173/");
        given(oAuthService.login("kakao", "code")).willReturn(loginAs("홍길동"));

        String html = controller.callback("kakao", "code").getBody();

        assertThat(html).contains("\"https://spacehub.example.com\"", "\"http://localhost:5173\"");
        assertThat(html).doesNotContain("\"*\"");
        assertThat(html).contains("access-token-value", "refresh-token-value", "mthub-oauth-success");
    }

    @Test
    void 프론트_주소를_설정하지_않으면_예전처럼_모든_주소로_전달한다() {
        ReflectionTestUtils.setField(controller, "frontendOrigins", "");
        given(oAuthService.login("kakao", "code")).willReturn(loginAs("홍길동"));

        String html = controller.callback("kakao", "code").getBody();

        assertThat(html).contains("var origins = [\"*\"]");
    }

    @Test
    void 이름에_스크립트_종료_태그가_있어도_스크립트가_끊기지_않는다() {
        ReflectionTestUtils.setField(controller, "frontendOrigins", "http://localhost:5173");
        // 소셜 계정의 닉네임을 공격자가 마음대로 정할 수 있다
        given(oAuthService.login("kakao", "code")).willReturn(loginAs("</script><script>alert(1)</script>"));

        String html = controller.callback("kakao", "code").getBody();

        assertThat(html).doesNotContain("</script><script>alert(1)");
        assertThat(html.indexOf("</script>")).isEqualTo(html.lastIndexOf("</script>")); // 닫는 태그는 우리 것 하나뿐
        assertThat(html).contains("\\u003c/script>");
    }

    @Test
    void 실패_메시지도_화면에는_HTML로_해석되지_않게_보여준다() {
        ReflectionTestUtils.setField(controller, "frontendOrigins", "http://localhost:5173");
        given(oAuthService.login("kakao", "bad")).willThrow(new RuntimeException("<img src=x onerror=alert(1)>"));

        String html = controller.callback("kakao", "bad").getBody();

        assertThat(html).doesNotContain("<img src=x");
        assertThat(html).contains("&lt;img src=x onerror=alert(1)&gt;");
        assertThat(html).contains("mthub-oauth-error");
    }

    @Test
    void 인가_코드가_없으면_오류_메시지를_전달한다() {
        ReflectionTestUtils.setField(controller, "frontendOrigins", "http://localhost:5173");

        String html = controller.callback("kakao", " ").getBody();

        assertThat(html).contains("mthub-oauth-error");
    }
}
