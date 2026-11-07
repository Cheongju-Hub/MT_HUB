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
flutter run -d chrome --dart-define-from-file=config/local.json
```

배포 환경에서는 HTTPS API 주소와 WSS 소켓 주소를 넣어 주세요. 서버 CORS 설정에서 프론트엔드 origin을 허용해야 해요.

## 연동 확인 순서

서버 담당자가 서버를 켜고, 프론트 담당자가 아래 순서로 확인해요. 앞 단계가 실패하면 뒤로 넘어가지 말고 그 단계부터 해결해요.

### 1. 서버 설정 확인

| 항목 | 값 | 확인할 사람 |
|---|---|---|
| CORS | 프론트 주소가 허용돼 있는지 | 서버 |
| `PAYMENT_PROVIDER` | 토스 테스트면 `toss`, 미설정이면 `mock` (`k8s/SECRETS.md`) | 서버 |
| 사진 저장소 | 업로드한 사진 주소가 외부에서 열리는지 | 서버 |

### 2. API 자동 확인 (약 1분)

앱이 쓰는 API 코드를 실제 서버에 그대로 실행해요. 회원가입부터 결제, 리뷰, 실시간 채팅까지 확인합니다.

```powershell
flutter test test/backend_e2e_test.dart --dart-define=E2E=true --dart-define-from-file=config/prod.json
```

테스트는 `e2e-*@test.com` 계정과 데이터를 남겨요. 시연 데이터에 섞이지 않게 끝나면 `test/cleanup_e2e.sql`로 지워주세요(개발 DB 전용).

### 2-1. 시연용 데모 데이터 넣기 (한 번만)

시연 화면이 비어 보이지 않게 서비스 15개(옵션·리뷰 포함)와 요청 8개(사장님 제안 포함)를 넣어요. Mock 앱과 같은 내용이에요(`lib/services/demo_catalog.dart`).

```powershell
flutter test test/tools/seed_demo_data_test.dart --dart-define=SEED=true --dart-define-from-file=config/prod.json
```

- 계정은 `demo-*@spacehub.test`, 비밀번호 `spacehub2026`이라 시연 때 그대로 로그인할 수 있어요. 사장님 계정은 `demo-host-1@spacehub.test`부터예요.
- 다시 실행해도 같은 서비스·요청은 건너뛰어요.
- 리뷰는 예약과 결제를 거쳐 만들어요. 서버의 `PAYMENT_PROVIDER`가 `mock`일 때만 리뷰까지 들어가요.

### 3. 화면에서 직접 확인

```powershell
flutter run -d chrome --dart-define-from-file=config/prod.json
```

계정 2개(게스트, 호스트)를 브라우저 창 2개에 따로 로그인해서 진행해요. 자동 테스트로 확인할 수 없는 항목입니다.

| 순서 | 할 일 | 확인할 것 |
|---|---|---|
| 1 | 게스트: 요청서를 쓰다가 나가서 임시저장 → 다시 열어 이어 쓰기 | 값이 그대로 돌아오는지 |
| 2 | 게스트: 요청 등록 후 수정 | 호스트 쪽 목록에도 반영되는지 |
| 3 | 호스트: 서비스 등록, 사진 여러 장 업로드 | 사진이 저장되고 다른 계정에서도 보이는지 |
| 4 | 호스트: 요청에 견적 보내기 | 게스트에게 알림 배너가 뜨는지. 안 뜨면 게스트의 마이 > 설정 > 알림 설정에서 저장을 한 번 눌러 서버 알림을 다시 켜요(11/8 이전 앱은 저장하면 서버 알림이 꺼졌어요) |
| 5 | 두 계정: 채팅 주고받기 | 새로고침 없이 바로 도착하는지 |
| 6 | 게스트: 견적 수락 → 예약 내역 → 결제 | 토스 창이 열리고 결제완료로 바뀌는지 |
| 7 | 게스트: 결제 후 리뷰 작성 | 호스트의 받은 리뷰에 보이는지 |
| 8 | 게스트: 예약 취소 | 환불 금액이 안내와 같은지 |
| 9 | 호스트: 즉시 예약 확정·거절 | 게스트 예약 상태가 바뀌는지 |
| 10 | 소셜 로그인 (카카오·네이버·구글) | 웹 팝업 로그인이 끝까지 되는지 |

브라우저 개발자 도구 Network 탭에서 CORS, 401, 404, 500 오류가 없는지도 함께 봐요.

### 4. 문제가 나오면

`docs/backend_todo.md`(서버 작업)나 `docs/qa_backlog.md`(프론트 작업)에 화면, 재현 순서, 응답 코드를 적어주세요.
