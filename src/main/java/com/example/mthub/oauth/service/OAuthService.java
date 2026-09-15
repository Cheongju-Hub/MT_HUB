package com.example.mthub.oauth.service;

import com.example.mthub.auth.JwtProvider;
import com.example.mthub.common.exception.CustomException;
import com.example.mthub.common.exception.ErrorCode;
import com.example.mthub.oauth.client.OAuthClient;
import com.example.mthub.oauth.client.OAuthUserInfo;
import com.example.mthub.user.dto.LoginResponse;
import com.example.mthub.user.entity.User;
import com.example.mthub.user.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.stream.Collectors;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class OAuthService {

    private final List<OAuthClient> oAuthClients;
    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final JwtProvider jwtProvider;

    private Map<String, OAuthClient> clientsByProvider;

    public String authorizeUrl(String provider) {
        return clientFor(provider).authorizeUrl();
    }

    @Transactional
    public LoginResponse login(String provider, String code) {
        OAuthClient client = clientFor(provider);
        OAuthUserInfo info = client.exchange(code);
        String providerKey = provider.toUpperCase();

        User user = userRepository.findByProviderAndProviderId(providerKey, info.providerId())
                .orElseGet(() -> createUser(providerKey, info));

        String token = jwtProvider.generate(user.getUserId());
        return new LoginResponse(user, token);
    }

    private User createUser(String providerKey, OAuthUserInfo info) {
        User user = User.builder()
                .email(resolveUniqueEmail(info.email(), providerKey, info.providerId()))
                .password(passwordEncoder.encode(UUID.randomUUID().toString()))
                .name(info.name())
                .provider(providerKey)
                .providerId(info.providerId())
                .build();
        return userRepository.save(user);
    }

    // 다른 계정(로컬 또는 다른 소셜)이 이미 같은 이메일을 쓰고 있으면 구분되는 이메일로 대체
    private String resolveUniqueEmail(String email, String providerKey, String providerId) {
        if (!userRepository.existsByEmail(email)) return email;
        String[] parts = email.split("@", 2);
        String local = parts.length > 0 ? parts[0] : "user";
        String domain = parts.length > 1 ? parts[1] : "mthub.local";
        return local + "+" + providerKey.toLowerCase() + providerId + "@" + domain;
    }

    private OAuthClient clientFor(String provider) {
        if (clientsByProvider == null) {
            clientsByProvider = oAuthClients.stream()
                    .collect(Collectors.toMap(OAuthClient::provider, c -> c));
        }
        OAuthClient client = clientsByProvider.get(provider.toLowerCase());
        if (client == null) {
            throw new CustomException(ErrorCode.UNSUPPORTED_OAUTH_PROVIDER);
        }
        return client;
    }
}
