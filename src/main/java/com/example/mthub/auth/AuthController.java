package com.example.mthub.auth;

import com.example.mthub.auth.dto.LogoutRequest;
import com.example.mthub.auth.dto.RefreshRequest;
import com.example.mthub.auth.dto.TokenResponse;
import com.example.mthub.common.ApiResponse;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/auth")
@RequiredArgsConstructor
public class AuthController {

    private final AuthService authService;

    // 액세스 토큰이 만료됐을 때 리프레시 토큰으로 새 토큰을 받는다 (인증 헤더 없이 호출)
    @PostMapping("/refresh")
    public ResponseEntity<ApiResponse<TokenResponse>> refresh(@Valid @RequestBody RefreshRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(authService.refresh(request.refreshToken())));
    }

    // 로그아웃 — 액세스 토큰이 이미 만료됐어도 호출할 수 있어야 해서 인증 없이 열어 둔다 (리프레시 토큰을 아는 사람만 폐기할 수 있음)
    @PostMapping("/logout")
    public ResponseEntity<ApiResponse<Void>> logout(
            @RequestBody(required = false) LogoutRequest request,
            @RequestHeader(value = "Authorization", required = false) String authorization) {
        String accessToken = authorization != null && authorization.startsWith("Bearer ") ? authorization.substring(7) : null;
        authService.logout(request == null ? null : request.refreshToken(), accessToken);
        return ResponseEntity.ok(ApiResponse.ok(null));
    }
}
