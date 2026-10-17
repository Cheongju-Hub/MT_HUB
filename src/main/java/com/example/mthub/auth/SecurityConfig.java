package com.example.mthub.auth;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.example.mthub.common.ApiResponse;
import jakarta.servlet.http.HttpServletResponse;
import lombok.RequiredArgsConstructor;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configuration.EnableWebSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;

import java.nio.charset.StandardCharsets;

@Configuration
@EnableWebSecurity
@RequiredArgsConstructor
public class SecurityConfig {

    private final JwtProvider jwtProvider;
    private final AccessTokenDenylist denylist;
    private final ObjectMapper objectMapper;

    // 테스트처럼 같은 IP 로 가입/로그인을 대량으로 하는 환경에서는 끌 수 있다 (auth.rate-limit.enabled=false)
    @Value("${auth.rate-limit.enabled:true}")
    private boolean rateLimitEnabled;
    @Value("${auth.rate-limit.login-per-minute:30}")
    private int loginPerMinute;
    @Value("${auth.rate-limit.signup-per-hour:60}")
    private int signupPerHour;
    @Value("${auth.rate-limit.refresh-per-minute:60}")
    private int refreshPerMinute;

    @Bean
    public PasswordEncoder passwordEncoder() {
        return new BCryptPasswordEncoder();
    }

    @Bean
    public SecurityFilterChain filterChain(HttpSecurity http) throws Exception {
        AuthRateLimitFilter rateLimitFilter = new AuthRateLimitFilter(
                rateLimitEnabled, loginPerMinute, signupPerHour, refreshPerMinute, objectMapper);
        http
                .csrf(AbstractHttpConfigurer::disable)
                .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .authorizeHttpRequests(auth -> auth
                        .requestMatchers(HttpMethod.OPTIONS, "/**").permitAll()
                        .requestMatchers(HttpMethod.POST, "/api/users/signup", "/api/users/login",
                                "/api/auth/refresh", "/api/auth/logout").permitAll()
                        .requestMatchers("/swagger-ui/**", "/v3/api-docs/**").permitAll()
                        .requestMatchers(HttpMethod.GET, "/api/oauth/**").permitAll()
                        // ✅ WebSocket 핸드셰이크 자체는 permitAll — 실제 인증은 STOMP CONNECT 프레임에서 처리
                        .requestMatchers("/ws-chat/**").permitAll()
                        .requestMatchers(HttpMethod.GET, "/files/services/**").permitAll()
                        .anyRequest().authenticated()
                )
                .exceptionHandling(e -> e
                        .authenticationEntryPoint((request, response, ex) -> {
                            try { writeJson(response, HttpServletResponse.SC_UNAUTHORIZED, "인증이 필요합니다."); }
                            catch (Exception ignored) {}
                        })
                        .accessDeniedHandler((request, response, ex) -> {
                            try { writeJson(response, HttpServletResponse.SC_FORBIDDEN, "접근 권한이 없습니다."); }
                            catch (Exception ignored) {}
                        })
                )
                .addFilterBefore(rateLimitFilter, UsernamePasswordAuthenticationFilter.class)
                .addFilterBefore(new JwtFilter(jwtProvider, denylist), UsernamePasswordAuthenticationFilter.class);

        return http.build();
    }

    private void writeJson(HttpServletResponse response, int status, String message) throws Exception {
        response.setStatus(status);
        response.setContentType(MediaType.APPLICATION_JSON_VALUE);
        response.setCharacterEncoding(StandardCharsets.UTF_8.name());
        response.getWriter().write(objectMapper.writeValueAsString(ApiResponse.fail(message)));
    }
}
