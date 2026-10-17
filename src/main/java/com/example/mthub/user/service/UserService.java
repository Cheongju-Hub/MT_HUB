package com.example.mthub.user.service;

import com.example.mthub.auth.AuthService;
import com.example.mthub.auth.LoginAttemptLimiter;
import com.example.mthub.auth.dto.TokenResponse;
import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.user.dto.*;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class UserService {

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final AuthService authService;
    private final LoginAttemptLimiter loginAttemptLimiter;

    // 가입되지 않은 이메일로 로그인해도 비밀번호 비교 시간이 같도록, 존재하지 않는 계정에는 이 해시와 비교한다 (응답 시간으로 가입 여부를 알아내지 못하게)
    private String dummyPasswordHash;

    @Transactional
    public UserResponse signup(UserSignupRequest request) {
        if (userRepository.existsByEmail(request.getEmail())) {
            throw new CustomException(ErrorCode.EMAIL_ALREADY_EXISTS);
        }

        User user = User.builder()
                .email(request.getEmail())
                .password(passwordEncoder.encode(request.getPassword()))
                .name(request.getName())
                .phone(request.getPhone())
                .build();

        return new UserResponse(userRepository.save(user));
    }

    @Transactional
    public LoginResponse login(UserLoginRequest request) {
        String email = request.getEmail();
        // 최근에 실패를 너무 많이 한 계정은 비밀번호가 맞아도 잠시 막는다 (가입되지 않은 이메일도 같은 방식으로 센다)
        loginAttemptLimiter.ensureNotLocked(email);

        User user = userRepository.findByEmail(email).orElse(null);
        boolean matched;
        if (user != null) {
            matched = passwordEncoder.matches(request.getPassword(), user.getPassword());
        } else {
            passwordEncoder.matches(request.getPassword(), dummyHash());
            matched = false;
        }

        // 이메일이 없는 경우와 비밀번호가 틀린 경우를 같은 응답으로 — 가입 여부가 드러나지 않게 한다
        if (!matched) {
            loginAttemptLimiter.recordFailure(email);
            throw new CustomException(ErrorCode.INVALID_CREDENTIALS);
        }

        loginAttemptLimiter.reset(email);
        return new LoginResponse(user, authService.issue(user));
    }

    private String dummyHash() {
        if (dummyPasswordHash == null) {
            dummyPasswordHash = passwordEncoder.encode("dummy-password-for-timing");
        }
        return dummyPasswordHash;
    }

    public UserResponse getUser(Long userId) {
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));
        return new UserResponse(user);
    }

    @Transactional
    public UserResponse updateUser(Long userId, UserUpdateRequest request) {
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));
        user.updateProfile(request.getName(), request.getPhone());
        return new UserResponse(user);
    }

    @Transactional
    public UserResponse updateNotificationSetting(Long userId, NotificationSettingRequest request) {
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));
        user.updateNotificationsEnabled(request.getEnabled());
        return new UserResponse(user);
    }

    /** 비밀번호를 바꾸면 다른 기기의 로그인은 모두 끊고, 지금 쓰는 기기는 계속 쓸 수 있게 새 토큰을 돌려준다 */
    @Transactional
    public TokenResponse changePassword(Long userId, PasswordChangeRequest request) {
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new CustomException(ErrorCode.USER_NOT_FOUND));
        if (!passwordEncoder.matches(request.getCurrentPassword(), user.getPassword())) {
            throw new CustomException(ErrorCode.INVALID_PASSWORD);
        }
        user.updatePassword(passwordEncoder.encode(request.getNewPassword()));
        authService.revokeAll(userId);
        return authService.issue(user);
    }
}
