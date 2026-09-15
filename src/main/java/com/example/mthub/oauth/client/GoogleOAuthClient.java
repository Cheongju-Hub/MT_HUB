package com.example.mthub.oauth.client;

import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.util.MultiValueMap;
import org.springframework.web.client.RestClient;

import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.util.Map;

@Component
public class GoogleOAuthClient implements OAuthClient {

    private final RestClient restClient = RestClient.create();

    @Value("${oauth.google.client-id}")
    private String clientId;

    @Value("${oauth.google.client-secret}")
    private String clientSecret;

    @Value("${oauth.google.redirect-uri}")
    private String redirectUri;

    @Override
    public String provider() {
        return "google";
    }

    @Override
    public String authorizeUrl() {
        String scope = URLEncoder.encode("openid email profile", StandardCharsets.UTF_8);
        return "https://accounts.google.com/o/oauth2/v2/auth"
                + "?client_id=" + clientId
                + "&redirect_uri=" + redirectUri
                + "&response_type=code"
                + "&scope=" + scope;
    }

    @Override
    @SuppressWarnings("unchecked")
    public OAuthUserInfo exchange(String code) {
        MultiValueMap<String, String> form = new LinkedMultiValueMap<>();
        form.add("code", code);
        form.add("client_id", clientId);
        form.add("client_secret", clientSecret);
        form.add("redirect_uri", redirectUri);
        form.add("grant_type", "authorization_code");

        Map<String, Object> tokenResponse;
        try {
            tokenResponse = restClient.post()
                    .uri("https://oauth2.googleapis.com/token")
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
                    .uri("https://www.googleapis.com/oauth2/v3/userinfo")
                    .header("Authorization", "Bearer " + accessToken)
                    .retrieve()
                    .body(Map.class);
        } catch (Exception e) {
            throw new CustomException(ErrorCode.OAUTH_LOGIN_FAILED);
        }
        if (userResponse == null) {
            throw new CustomException(ErrorCode.OAUTH_LOGIN_FAILED);
        }

        String id = String.valueOf(userResponse.get("sub"));
        Object emailObj = userResponse.get("email");
        Object nameObj = userResponse.get("name");
        String email = emailObj != null ? emailObj.toString() : "google_" + id + "@mthub.local";
        String name = nameObj != null ? nameObj.toString() : "구글사용자" + id;

        return new OAuthUserInfo(id, email, name);
    }
}
