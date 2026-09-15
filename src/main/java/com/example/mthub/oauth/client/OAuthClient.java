package com.example.mthub.oauth.client;

public interface OAuthClient {

    String provider();

    String authorizeUrl();

    OAuthUserInfo exchange(String code);
}
