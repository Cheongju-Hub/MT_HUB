package com.example.mthub.oauth.controller;

import com.example.mthub.common.ApiResponse;
import com.example.mthub.oauth.service.OAuthService;
import com.example.mthub.user.dto.LoginResponse;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@Slf4j
@RestController
@RequestMapping("/api/oauth")
@RequiredArgsConstructor
public class OAuthController {

    private final OAuthService oAuthService;
    private final ObjectMapper objectMapper;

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
            String payload = objectMapper.writeValueAsString(loginResponse);
            return ResponseEntity.ok(successHtml(payload));
        } catch (Exception e) {
            log.warn("OAuth callback failed for provider={}: {}", provider, e.getMessage());
            String message = e.getMessage() != null ? e.getMessage() : "소셜 로그인에 실패했어요";
            return ResponseEntity.ok(errorHtml(message));
        }
    }

    private String successHtml(String payloadJson) {
        return "<!DOCTYPE html><html><body>"
                + "<script>"
                + "if (window.opener) { window.opener.postMessage(JSON.stringify({type: 'mthub-oauth-success', data: " + payloadJson + "}), '*'); }"
                + "window.close();"
                + "</script>"
                + "로그인 완료! 창을 닫는 중..."
                + "</body></html>";
    }

    private String errorHtml(String message) {
        String escaped = message.replace("\\", "\\\\").replace("'", "\\'").replace("\n", " ");
        return "<!DOCTYPE html><html><body>"
                + "<script>"
                + "if (window.opener) { window.opener.postMessage(JSON.stringify({type: 'mthub-oauth-error', message: '" + escaped + "'}), '*'); }"
                + "window.close();"
                + "</script>"
                + "로그인 실패: " + message
                + "</body></html>";
    }
}
