package com.example.mthub.auth;

import com.example.mthub.auth.dto.TokenResponse;
import com.example.mthub.auth.entity.RefreshToken;
import com.example.mthub.auth.repository.RefreshTokenRepository;
import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.user.entity.User;
import lombok.RequiredArgsConstructor;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Duration;
import java.time.LocalDateTime;
import java.util.Base64;
import java.util.HexFormat;
import java.util.UUID;

// ✅ 토큰 발급, 갱신(회전), 폐기
//  - 로그인하면 액세스 토큰(짧게)과 리프레시 토큰(길게)을 함께 발급한다.
//  - 리프레시 토큰은 한 번 쓰면 새 토큰으로 교체되고, 이미 교체된 토큰이 다시 쓰이면 탈취로 보고 그 로그인 묶음 전체를 폐기한다.
//  - 로그아웃, 비밀번호 변경 시 리프레시 토큰을 폐기해서 더 이상 새 액세스 토큰을 받을 수 없게 한다.
@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class AuthService {

    // 같은 토큰으로 거의 동시에 온 요청(여러 요청이 한꺼번에 만료돼 갱신을 겹쳐 호출한 경우)은 탈취로 보지 않고 거부만 한다
    private static final Duration REUSE_GRACE = Duration.ofSeconds(10);
    private static final SecureRandom RANDOM = new SecureRandom();

    private final RefreshTokenRepository refreshTokenRepository;
    private final JwtProvider jwtProvider;
    private final AccessTokenDenylist denylist;

    @Value("${jwt.refresh-expiration-days}")
    private long refreshExpirationDays;

    /** 로그인 성공 시 새 로그인 묶음으로 토큰을 발급한다 */
    @Transactional
    public TokenResponse issue(User user) {
        return createPair(user, UUID.randomUUID().toString());
    }

    /**
     * 리프레시 토큰으로 새 토큰 묶음을 받는다. 쓴 토큰은 폐기하고 새 토큰으로 교체한다(회전).
     * 폐기 처리를 남기려고 실패(예외)해도 롤백하지 않는다.
     */
    @Transactional(noRollbackFor = CustomException.class)
    public TokenResponse refresh(String rawRefreshToken) {
        RefreshToken token = refreshTokenRepository.findByTokenHashForUpdate(hash(rawRefreshToken))
                .orElseThrow(() -> new CustomException(ErrorCode.INVALID_REFRESH_TOKEN));
        LocalDateTime now = LocalDateTime.now();

        if (token.isRevoked()) {
            // 이미 교체된 토큰이 다시 왔다: 방금 교체된 거면 동시 요청일 수 있어 거부만, 시간이 지났으면 탈취로 보고 묶음 전체 폐기
            if (!token.getRevokedAt().isAfter(now.minus(REUSE_GRACE))) {
                refreshTokenRepository.revokeFamily(token.getFamilyId(), now);
            }
            throw new CustomException(ErrorCode.INVALID_REFRESH_TOKEN);
        }
        if (token.isExpired(now)) {
            token.revoke(now);
            throw new CustomException(ErrorCode.INVALID_REFRESH_TOKEN);
        }

        token.revoke(now);
        return createPair(token.getUser(), token.getFamilyId());
    }

    /** 로그아웃 — 리프레시 토큰의 로그인 묶음을 폐기하고, 쓰던 액세스 토큰은 만료 전에도 바로 쓸 수 없게 한다 */
    @Transactional
    public void logout(String rawRefreshToken, String accessToken) {
        if (rawRefreshToken != null && !rawRefreshToken.isBlank()) {
            refreshTokenRepository.findByTokenHashForUpdate(hash(rawRefreshToken)).ifPresent(token ->
                    refreshTokenRepository.revokeFamily(token.getFamilyId(), LocalDateTime.now()));
        }
        if (accessToken != null && !accessToken.isBlank()) {
            try {
                JwtProvider.AccessClaims claims = jwtProvider.parse(accessToken);
                denylist.deny(claims.jti(), claims.expiresAtMillis());
            } catch (Exception ignored) {
                // 이미 만료됐거나 올바르지 않은 토큰이면 막을 것이 없다
            }
        }
    }

    /** 사용자의 모든 로그인(기기)을 로그아웃 처리 — 비밀번호를 바꿨을 때 */
    @Transactional
    public void revokeAll(Long userId) {
        refreshTokenRepository.revokeAllByUser(userId, LocalDateTime.now());
    }

    /** 만료된 지 하루가 지난 토큰 정리 */
    @Transactional
    public int purgeExpired() {
        return refreshTokenRepository.deleteExpiredBefore(LocalDateTime.now().minusDays(1));
    }

    private TokenResponse createPair(User user, String familyId) {
        byte[] bytes = new byte[32];
        RANDOM.nextBytes(bytes);
        String raw = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);

        refreshTokenRepository.save(RefreshToken.builder()
                .user(user)
                .tokenHash(hash(raw))
                .familyId(familyId)
                .expiresAt(LocalDateTime.now().plusDays(refreshExpirationDays))
                .build());

        return new TokenResponse(jwtProvider.generate(user.getUserId()), raw, jwtProvider.accessExpirationSeconds());
    }

    // 원문 대신 해시를 저장한다 — 토큰은 추측할 수 없는 무작위 값이라 빠른 해시(SHA-256)로 충분하다
    static String hash(String raw) {
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256").digest(raw.getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(digest);
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }
}
