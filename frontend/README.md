# MT_HUB Frontend

Flutter web client for MT_HUB.

## Local dev

```bash
flutter pub get
flutter run -d web-server --web-port=5173
```

No configuration needed — the API base URL and WebSocket URL default to `http://localhost:8080`.

## Cloud deployment

The backend URL is baked in at **build time** via `--dart-define`, not read at runtime, since this is a static web build:

```bash
flutter build web --release \
  --dart-define=API_BASE_URL=https://<backend 도메인>/api \
  --dart-define=WS_BASE_URL=wss://<backend 도메인>/ws-chat
```

`WS_BASE_URL` must use `wss://` (not `ws://`) once the page itself is served over `https://` — browsers block insecure WebSocket connections from a secure page as mixed content, so the chat feature will silently fail to connect if this is missed.

A `Dockerfile` is included (Flutter build → nginx static serve):
```bash
docker build \
  --build-arg API_BASE_URL=https://<backend 도메인>/api \
  --build-arg WS_BASE_URL=wss://<backend 도메인>/ws-chat \
  -t mthub-frontend .
docker run -p 80:80 mthub-frontend
```
