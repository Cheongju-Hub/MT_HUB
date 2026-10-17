package com.example.mthub.user.controller;

import com.example.mthub.auth.dto.TokenResponse;
import com.example.mthub.common.ApiResponse;
import com.example.mthub.user.dto.*;
import com.example.mthub.user.service.UserService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/users")
@RequiredArgsConstructor
public class UserController {

    private final UserService userService;

    @PostMapping("/signup")
    public ResponseEntity<ApiResponse<UserResponse>> signup(
            @Valid @RequestBody UserSignupRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(ApiResponse.ok(userService.signup(request)));
    }

    @PostMapping("/login")
    public ResponseEntity<ApiResponse<LoginResponse>> login(
            @Valid @RequestBody UserLoginRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(userService.login(request)));
    }

    @GetMapping("/me")
    public ResponseEntity<ApiResponse<UserResponse>> getMe(
            @AuthenticationPrincipal Long userId) {
        return ResponseEntity.ok(ApiResponse.ok(userService.getUser(userId)));
    }

    @PatchMapping("/me")
    public ResponseEntity<ApiResponse<UserResponse>> updateMe(
            @AuthenticationPrincipal Long userId,
            @Valid @RequestBody UserUpdateRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(userService.updateUser(userId, request)));
    }

    @PatchMapping("/me/password")
    public ResponseEntity<ApiResponse<TokenResponse>> changePassword(
            @AuthenticationPrincipal Long userId,
            @Valid @RequestBody PasswordChangeRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(userService.changePassword(userId, request)));
    }

    @PatchMapping("/me/notification-setting")
    public ResponseEntity<ApiResponse<UserResponse>> updateNotificationSetting(
            @AuthenticationPrincipal Long userId,
            @Valid @RequestBody NotificationSettingRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(userService.updateNotificationSetting(userId, request)));
    }
}
