package com.example.mthub.oauth.client;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.util.MultiValueMap;
import org.springframework.web.client.RestClient;

import java.util.Map;

@Component
public class KakaoOAuthClient implements OAuthClient {

    private final RestClient restClient = RestClient.create();

    @Value("${oauth.kakao.client-id}")
    private String clientId;

    @Value("${oauth.kakao.client-secret}")
    private String clientSecret;

    @Value("${oauth.kakao.redirect-uri}")
    private String redirectUri;

    @Override
    public String provider() {
        return "kakao";
    }

    @Override
    public String authorizeUrl() {
        return "https://kauth.kakao.com/oauth/authorize"
                + "?client_id=" + clientId
                + "&redirect_uri=" + redirectUri
                + "&response_type=code";
    }

    @Override
    @SuppressWarnings("unchecked")
    public OAuthUserInfo exchange(String code) {
        MultiValueMap<String, String> form = new LinkedMultiValueMap<>();
        form.add("grant_type", "authorization_code");
        form.add("client_id", clientId);
        form.add("redirect_uri", redirectUri);
        form.add("code", code);
        if (clientSecret != null && !clientSecret.isBlank()) {
            form.add("client_secret", clientSecret);
        }

        Map<String, Object> tokenResponse;
        try {
            tokenResponse = restClient.post()
                    .uri("https://kauth.kakao.com/oauth/token")
                    .contentType(MediaType.APPLICATION_FORM_URLENCODED)
                    .body(form)
                    .retrieve()
                    .body(Map.class);
        } catch (Exception e) {
            throw new CustomException(ErrorCode.OAUTH_LOGIN_FAILED);
        }
        String accessToken = tokenResponse != null ? (String) tokenResponse.get("access_token") : null;
        if (accessToken == null) {
            throw new CustomException(ErrorCode.OAUTH_LOGIN_FAILED);
        }

        Map<String, Object> userResponse;
        try {
            userResponse = restClient.get()
                    .uri("https://kapi.kakao.com/v2/user/me")
                    .header("Authorization", "Bearer " + accessToken)
                    .retrieve()
                    .body(Map.class);
        } catch (Exception e) {
            throw new CustomException(ErrorCode.OAUTH_LOGIN_FAILED);
        }
        if (userResponse == null) {
            throw new CustomException(ErrorCode.OAUTH_LOGIN_FAILED);
        }

        String id = String.valueOf(userResponse.get("id"));
        String email = null;
        String nickname = null;
        if (userResponse.get("kakao_account") instanceof Map<?, ?> kakaoAccount) {
            Object emailObj = kakaoAccount.get("email");
            email = emailObj != null ? emailObj.toString() : null;
            if (kakaoAccount.get("profile") instanceof Map<?, ?> profile) {
                Object nicknameObj = profile.get("nickname");
                nickname = nicknameObj != null ? nicknameObj.toString() : null;
            }
        }
        if (email == null) email = "kakao_" + id + "@mthub.local";
        if (nickname == null) nickname = "카카오사용자" + id;

        return new OAuthUserInfo(id, email, nickname);
    }
}
