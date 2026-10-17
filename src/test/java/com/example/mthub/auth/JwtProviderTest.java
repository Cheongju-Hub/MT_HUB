package com.example.mthub.auth;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class JwtProviderTest {

    private static final String SECRET = "unit-test-secret-key-must-be-at-least-32-bytes-long";

    @Test
    void 발급한_토큰에서_사용자와_고유_식별자와_만료시각을_읽는다() {
        JwtProvider provider = new JwtProvider(SECRET, 60_000);

        JwtProvider.AccessClaims claims = provider.parse(provider.generate(42L));

        assertThat(claims.userId()).isEqualTo(42L);
        assertThat(claims.jti()).isNotBlank();
        assertThat(claims.expiresAtMillis()).isGreaterThan(System.currentTimeMillis());
        assertThat(provider.accessExpirationSeconds()).isEqualTo(60);
    }

    @Test
    void 토큰마다_고유_식별자가_다르다() {
        JwtProvider provider = new JwtProvider(SECRET, 60_000);

        assertThat(provider.parse(provider.generate(1L)).jti()).isNotEqualTo(provider.parse(provider.generate(1L)).jti());
    }

    @Test
    void 만료된_토큰과_변조된_토큰과_다른_키로_서명된_토큰은_유효하지_않다() {
        JwtProvider provider = new JwtProvider(SECRET, 60_000);
        JwtProvider expired = new JwtProvider(SECRET, -1_000);
        JwtProvider otherKey = new JwtProvider("another-secret-key-also-at-least-32-bytes-long", 60_000);

        assertThat(provider.isValid(expired.generate(1L))).isFalse();
        assertThat(provider.isValid(otherKey.generate(1L))).isFalse();
        String token = provider.generate(1L);
        assertThat(provider.isValid(token.substring(0, token.length() - 3) + "abc")).isFalse();
        assertThat(provider.isValid("not-a-jwt")).isFalse();
        assertThat(provider.isValid(token)).isTrue();
    }

    @Test
    void 비밀키가_32바이트보다_짧으면_시작하지_못한다() {
        assertThatThrownBy(() -> new JwtProvider("too-short-secret", 60_000))
                .isInstanceOf(IllegalStateException.class)
                .hasMessageContaining("32바이트");
    }
}
