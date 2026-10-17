# SPACE HUB 프론트엔드 연동 점검표

백엔드에 새로 필요한 작업은 **`docs/backend_todo.md`**에 정리돼 있어요. 이 문서는 연결할 때 확인할 항목이에요.

## 화면만 확인 (서버 없이)

```powershell
flutter pub get
flutter run -d chrome --dart-define=MOCK_MODE=true
```

로그인 화면의 "🧪 데모로 둘러보기"로 바로 들어가서 홈 → 탐색 → AI 픽 → 결제 흐름을 확인할 수 있어요. 자세한 내용은 `MOCK_MODE_GUIDE.md`에 있어요.

## 실제 백엔드 연결

Mock 모드는 기본으로 꺼져 있어요. 백엔드가 `http://localhost:8080/api`에서 실행 중이면:

```powershell
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8080/api --dart-define=WS_BASE_URL=ws://localhost:8080/ws-chat
```

배포 환경에서는 HTTPS API 주소와 WSS 소켓 주소를 넣어 주세요. 서버 CORS 설정에서 프론트엔드 origin을 허용해야 해요.

## 확인 순서

1. **로그인·회원가입**: 응답에 `name`, `email`, `token`, `userId`가 있는지 확인해요.
2. **게시글**: `GET /posts` 응답에 `userId`가 있어야 홈·탐색에서 "내 요청"을 구분해요.
3. **서비스**: `GET /services`가 배열을 반환하고, 옵션마다 `price`와 `capacity`가 있는지 확인해요.
4. **예약**: `GET /reservations/me`에 `paymentStatus`와 `quoteId`가 있는지 확인해요(`docs/backend_todo.md` 2번).
5. **결제**: 예약 내역에서 결제하기 → `POST /payments/prepare` → `POST /payments/confirm`이 순서대로 호출되는지 확인해요.
6. **AI 픽**: 매칭 화면에서 `POST /ai-pick/matches`, 알림 보내기에서 `POST /ai-pick/notifications`가 호출되는지 확인해요.
7. **알림**: 호스트 계정으로 로그인해 두고 알림을 보냈을 때 상단 배너가 뜨는지 확인해요. 소켓 큐가 없으면 최대 30초 걸려요.
8. **오류**: Chrome 개발자 도구 Network 탭에서 CORS, 401, 404, 500 오류가 없는지 확인해요.
9. **카테고리**: 백엔드 enum이 `PENSION`, `CHARTER_BUS`, `RESTAURANT`, `WORKSHOP`, `PARTY_ROOM`과 맞는지 확인해요. 바뀌었다면 `lib/services/api_service.dart`의 `_categoryToBackend`, `_catLabels`를 함께 고쳐야 해요.

## 아직 프론트 샘플 데이터를 쓰는 부분

- 카테고리 화면과 요청서의 **시세 숫자**는 `lib/models/reverse_data.dart`의 샘플이에요. 시세 API가 생기면 교체해요(`docs/backend_todo.md` 7번).
- **비밀번호 재설정**은 화면만 있고 API 호출이 없어요(`docs/backend_todo.md` 6번).
