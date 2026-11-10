# SPACE HUB 프론트엔드

> 이어서 작업할 사람은 먼저 [docs/handover_1110.md](docs/handover_1110.md)(방향 점검·발표 전 할 일)를 보세요.

펜션·식당·전세버스·워크숍·파티룸 역매칭 서비스의 Flutter 웹·안드로이드 프론트엔드입니다. 이용자가 조건을 등록하면 업체가 먼저 견적을 제안하는 흐름을 핵심으로 합니다.

## 로컬 실행

```powershell
flutter pub get
flutter run -d chrome --dart-define=MOCK_MODE=true
```

위 명령은 서버 없이 화면과 사용자 흐름을 확인하는 개발용 Mock 모드예요. 자세한 내용은 `MOCK_MODE_GUIDE.md`에 있어요.

**옵션 없이 실행하거나 빌드하면 실제 백엔드에 연결돼요(기본값).** 이 경우 로그인 화면의 데모 버튼은 나오지 않아요.

> 11/7 개발 마감과 11/8 오전까지의 마무리 상태는 **`docs/frontend_closeout_1107.md`**에 정리돼 있어요.
> 발표·전시 시연 순서와 계정은 **`docs/demo_script.md`**에 있어요.

> 백엔드 담당자는 **`docs/backend_todo.md`**부터 읽어 주세요. 이번 프론트 작업으로 생긴 백엔드 할 일이 한 장에 정리돼 있어요.

## 실제 백엔드 연결

백엔드 서버가 `localhost:8080`에서 실행 중일 때: 

```powershell
flutter run -d chrome --dart-define-from-file=config/local.json
```

API 주소는 빌드 시 지정합니다. 배포 환경에서는 HTTPS API와 WSS 주소를 사용하세요. 서버의 CORS 설정에서 웹 프론트엔드 origin을 허용해야 합니다.

현재 프론트엔드 API 서비스는 인증, 게시글/견적, 서비스 탐색, 찜, 알림 등 기존 엔드포인트를 호출합니다. 실제 연동 여부는 실행 중인 백엔드와 API 응답 구조에 따라 달라집니다. 아래 항목을 확인해야 실제 연동 완료로 볼 수 있습니다.

- 백엔드 서버가 실행 중이고 웹 CORS에서 프론트엔드 origin을 허용하는지
- 로그인/회원가입 응답 필드가 프론트엔드에서 기대하는 `name`, `email`, `token`, `userId`와 일치하는지
- 서비스/게시글 응답 필드와 카테고리 enum이 일치하는지
- 카테고리 표시명(펜션·식당·전세버스·워크숍·파티룸)이 백엔드 enum에 올바르게 매핑되는지

현재 카테고리 매핑은 백엔드 enum(`PENSION`, `CHARTER_BUS`, `RESTAURANT`, `WORKSHOP`, `PARTY_ROOM`)을 기준으로 합니다. 백엔드 enum이 변경됐다면 `lib/services/api_service.dart`의 `_categoryToBackend`와 `_catLabels`를 함께 수정해야 합니다.

Chrome에서 실행할 때 `localhost:8080`은 **Chrome이 실행되는 컴퓨터**를 가리킵니다. Android 에뮬레이터나 실제 휴대폰에서는 해당 환경에서 접근 가능한 백엔드 주소로 `API_BASE_URL`을 지정해야 합니다.

새로 추가된 기능의 API 명세는 아래 문서에 있어요.

- `docs/ai_pick_api.md`: AI 픽 매칭(`POST /ai-pick/matches`), 호스트 알림(`POST /ai-pick/notifications`), 실시간 알림 큐
- `docs/payment_api.md`: 결제 준비(`POST /payments/prepare`)와 승인(`POST /payments/confirm`). 기존 `PATCH /reservations/{id}/pay`는 더 이상 쓰지 않아요.

## 테스트

```powershell
# 연동 형식 + 화면 흐름 (서버 없이, 스크린샷은 build/qa) — CI와 같은 명령
flutter test test/api_contract_test.dart test/toss_result_test.dart test/search_keywords_test.dart test/qa --dart-define=MOCK_MODE=true --timeout 60s

# 작은 화면·큰 글씨로 같은 흐름 확인 (QA_DEVICE=small 또는 large_text)
flutter test test/qa/qa_core_flow_test.dart --dart-define=MOCK_MODE=true --dart-define=QA_DEVICE=small --timeout 60s

# 서버 실패·시간 초과 처리
flutter test test/api_failure_test.dart test/chat_socket_reconnect_test.dart test/qa/qa_error_states_test.dart test/qa/qa_real_flow_test.dart --timeout 60s

# 실제 서버 연동 (BACKEND_CONNECTION_CHECKLIST.md 참고) — 주소를 안 주면 localhost:8080으로 가요
flutter test test/backend_e2e_test.dart --dart-define=E2E=true --dart-define-from-file=config/prod.json

# 배포용 빌드 (Vercel 워크플로와 같은 주소)
flutter build web --release --dart-define-from-file=config/prod.json
flutter build apk --release --dart-define-from-file=config/prod.json
```

GitHub Actions의 `Frontend CI`는 PR을 열거나 Actions 탭에서 직접 실행할 때 분석, 테스트, 웹 빌드를 돌려요. develop에 바로 push할 때는 돌지 않으니 위 명령을 로컬에서 실행해 주세요.

## 앱 빌드

```powershell
flutter build apk --release --split-per-abi --dart-define-from-file=config/prod.json
```

서버 없이 시연하는 백업 앱은 `--dart-define-from-file=config/mock.json`으로 빌드해요. 아직 디버그 키로 서명하고 있어서, 스토어에 올리려면 정식 서명이 필요해요.

## 자주 바꾸는 자산


- 앱·웹 아이콘: `test/tools/gen_app_icons_test.dart`를 고쳐 실행
- 폰트: `tool/subset_fonts.sh` (앱에 필요한 글자만 남긴 폰트를 번들해요. 빠진 글자는 기기 글꼴로 보여요)

# 배포
- web front : vercel (mthubtest.vercel.app)
