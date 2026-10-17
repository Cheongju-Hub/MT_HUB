package com.example.mthub.oauth.controller;

import com.example.mthub.common.ApiResponse;
import com.example.mthub.oauth.service.OAuthService;
import com.example.mthub.user.dto.LoginResponse;
import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.annotation.PostConstruct;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.util.HtmlUtils;

import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

@Slf4j
@RestController
@RequestMapping("/api/oauth")
@RequiredArgsConstructor
public class OAuthController {

    private final OAuthService oAuthService;
    private final ObjectMapper objectMapper;

    // 로그인 결과(토큰)를 받아도 되는 프론트 주소 (쉼표로 구분). 비어 있으면 아무 주소로나 보내는 예전 방식(위험)으로 동작한다
    @Value("${app.frontend-origins:}")
    private String frontendOrigins;

    @PostConstruct
    void warnWhenOriginsNotConfigured() {
        if (allowedOrigins().contains("*")) {
            log.warn("⚠ FRONTEND_ORIGINS 가 설정되지 않아 소셜 로그인 결과를 모든 주소로 전달합니다. "
                    + "다른 사이트가 로그인 팝업을 열어 토큰을 가로챌 수 있으니, 배포에서는 프론트 주소로 설정하세요.");
        }
    }

    // 브라우저에서 바로 열면 제공자 로그인 화면으로 리다이렉트 (팝업으로 열림)
    @GetMapping("/{provider}/authorize")
    public ResponseEntity<Void> authorize(@PathVariable String provider) {
        String url = oAuthService.authorizeUrl(provider);
        return ResponseEntity.status(HttpStatus.FOUND)
                .header(HttpHeaders.LOCATION, url)
                .build();
    }

    // 프론트가 직접 URL을 받아서 열고 싶을 때
    @GetMapping("/{provider}/authorize-url")
    public ResponseEntity<ApiResponse<String>> authorizeUrl(@PathVariable String provider) {
        return ResponseEntity.ok(ApiResponse.ok(oAuthService.authorizeUrl(provider)));
    }

    // 제공자가 인가 코드와 함께 리다이렉트해오는 콜백 — 로그인 처리 후
    // 팝업을 연 원래 창(opener)에 postMessage로 결과를 전달하고 스스로 닫힘
    @GetMapping(value = "/{provider}/callback", produces = MediaType.TEXT_HTML_VALUE)
    public ResponseEntity<String> callback(
            @PathVariable String provider,
            @RequestParam(required = false) String code) {
        if (code == null || code.isBlank()) {
            return ResponseEntity.ok(errorHtml("인가 코드가 없어요"));
        }
        try {
            LoginResponse loginResponse = oAuthService.login(provider, code);
            return ResponseEntity.ok(successHtml(loginResponse));
        } catch (Exception e) {
            log.warn("OAuth callback failed for provider={}: {}", provider, e.getMessage());
            String message = e.getMessage() != null ? e.getMessage() : "소셜 로그인에 실패했어요";
            return ResponseEntity.ok(errorHtml(message));
        }
    }

    private String successHtml(LoginResponse loginResponse) {
        Map<String, Object> message = new LinkedHashMap<>();
        message.put("type", "mthub-oauth-success");
        message.put("data", loginResponse);
        return page(message, "로그인 완료! 창을 닫는 중...");
    }

    private String errorHtml(String message) {
        Map<String, Object> payload = new LinkedHashMap<>();
        payload.put("type", "mthub-oauth-error");
        payload.put("message", message);
        // 제공자가 준 문구가 섞일 수 있으므로 화면에 보여줄 때는 HTML 로 해석되지 않게 한다
        return page(payload, "로그인 실패: " + HtmlUtils.htmlEscape(message));
    }

    // 결과를 허용된 프론트 주소로만 postMessage 한다 — 다른 주소의 창은 이 메시지를 받지 못한다
    private String page(Map<String, Object> message, String visibleText) {
        try {
            // 값 안에 </script> 같은 문자열이 있어도 스크립트가 끊기지 않도록 < 를 이스케이프한다
            String json = safeForScript(objectMapper.writeValueAsString(message));
            String origins = safeForScript(objectMapper.writeValueAsString(allowedOrigins()));
            return "<!DOCTYPE html><html><body>"
                    + "<script>"
                    + "var m = JSON.stringify(" + json + ");"
                    + "var origins = " + origins + ";"
                    + "if (window.opener) { origins.forEach(function (o) { window.opener.postMessage(m, o); }); }"
                    + "window.close();"
                    + "</script>"
                    + visibleText
                    + "</body></html>";
        } catch (JsonProcessingException e) {
            throw new IllegalStateException(e);
        }
    }

    private static String safeForScript(String json) {
        return json.replace("<", "\\u003c").replace("\u2028", "\\u2028").replace("\u2029", "\\u2029");
    }

    private List<String> allowedOrigins() {
        List<String> origins = Arrays.stream(frontendOrigins == null ? new String[0] : frontendOrigins.split(","))
                .map(String::trim)
                .filter(o -> !o.isEmpty())
                .map(o -> o.endsWith("/") ? o.substring(0, o.length() - 1) : o)
                .toList();
        return origins.isEmpty() ? List.of("*") : origins;
    }
}
