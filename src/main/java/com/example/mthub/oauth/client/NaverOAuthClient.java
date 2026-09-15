package com.example.mthub.oauth.client;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;
import org.springframework.web.util.UriComponentsBuilder;

import java.util.Map;

@Component
public class NaverOAuthClient implements OAuthClient {

    // 네이버는 요청/콜백 간 state 값이 일치해야 하므로 고정값 사용 (세션 기반 CSRF 추적은 생략한 단순화 버전)
    private static final String FIXED_STATE = "mthub_oauth_state";

    private final RestClient restClient = RestClient.create();

    @Value("${oauth.naver.client-id}")
    private String clientId;

    @Value("${oauth.naver.client-secret}")
    private String clientSecret;

    @Value("${oauth.naver.redirect-uri}")
    private String redirectUri;

    @Override
    public String provider() {
        return "naver";
    }

    @Override
    public String authorizeUrl() {
        return "https://nid.naver.com/oauth2.0/authorize"
                + "?response_type=code"
                + "&client_id=" + clientId
                + "&redirect_uri=" + redirectUri
                + "&state=" + FIXED_STATE;
    }

    @Override
    @SuppressWarnings("unchecked")
    public OAuthUserInfo exchange(String code) {
        String tokenUrl = UriComponentsBuilder.fromUriString("https://nid.naver.com/oauth2.0/token")
                .queryParam("grant_type", "authorization_code")
                .queryParam("client_id", clientId)
                .queryParam("client_secret", clientSecret)
                .queryParam("code", code)
                .queryParam("state", FIXED_STATE)
                .toUriString();

        Map<String, Object> tokenResponse;
        try {
            tokenResponse = restClient.get().uri(tokenUrl).retrieve().body(Map.class);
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
                    .uri("https://openapi.naver.com/v1/nid/me")
                    .header("Authorization", "Bearer " + accessToken)
                    .retrieve()
                    .body(Map.class);
        } catch (Exception e) {
            throw new CustomException(ErrorCode.OAUTH_LOGIN_FAILED);
        }

        Object responseObj = userResponse != null ? userResponse.get("response") : null;
        if (!(responseObj instanceof Map<?, ?> profile)) {
            throw new CustomException(ErrorCode.OAUTH_LOGIN_FAILED);
        }

        String id = String.valueOf(profile.get("id"));
        Object emailObj = profile.get("email");
        Object nameObj = profile.get("name");
        String email = emailObj != null ? emailObj.toString() : "naver_" + id + "@mthub.local";
        String name = nameObj != null ? nameObj.toString() : "네이버사용자" + id;

        return new OAuthUserInfo(id, email, name);
    }
}
