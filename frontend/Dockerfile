# ── 빌드 스테이지 ─────────────────────────────
FROM ghcr.io/cirruslabs/flutter:stable AS build
WORKDIR /app

# 배포 시 이 두 값을 반드시 실제 백엔드 도메인으로 지정할 것:
#   docker build \
#     --build-arg API_BASE_URL=https://<백엔드 도메인>/api \
#     --build-arg WS_BASE_URL=wss://<백엔드 도메인>/ws-chat \
#     -t cheongju-hub-frontend .
# (https로 서빙되는 페이지에서는 WS_BASE_URL이 반드시 wss:// 여야 함 — ws://는 브라우저가 혼합 콘텐츠로 차단)
ARG API_BASE_URL=http://localhost:8080/api
ARG WS_BASE_URL=ws://localhost:8080/ws-chat

COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get

COPY . .
RUN flutter build web --release \
    --dart-define=API_BASE_URL=${API_BASE_URL} \
    --dart-define=WS_BASE_URL=${WS_BASE_URL}

# ── 실행 스테이지 ─────────────────────────────
FROM nginx:alpine
COPY --from=build /app/build/web /usr/share/nginx/html
EXPOSE 80
