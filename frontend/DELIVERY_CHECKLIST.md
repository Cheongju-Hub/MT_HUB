# SPACE HUB 프론트엔드 — 작업 범위

## 화면

- **앱 시작**: 첫 실행은 온보딩, 이후 로그인, 저장된 세션이 있으면 홈으로 이동해요.
- **로그인**: 카카오·네이버·구글 간편 로그인(공식 심볼), 이메일 로그인 창, 비밀번호 재설정 화면
- **회원가입**: 이름 → 이메일 → 비밀번호 → 약관 4단계, 가입 후 환영 화면
- **홈**
  - 상황별 인사 (제안 도착 / 결제 대기 / 처음)
  - AI 검색바, 카테고리 5개 → 바로 요청서
  - 진행 중: 요청 → 제안 도착 → 예약 → 결제 진행 표시와 행동 버튼
  - 내 요청에 맞는 곳(인원·예산 기준) / 바로 예약할 수 있어요(카테고리·평점순)
  - 다른 사람들의 요청
- **탐색(요청 보드)**: 내 요청 / 다른 요청, 요청 검색, 카테고리 필터, 정렬, 제안 현황
- **AI 픽**: 조건 입력 → 매칭 결과에서 호스트 선택 → 알림 전송 완료 → (선택) 견적 게시글 등록
- **결제**: 결제 수단(간편결제·카드 할부·계좌이체·휴대폰), 약관 동의, 결제 진행, 완료 영수증
- **알림**: 새 알림이 오면 앱 상단 배너

## 실행

화면만 확인(서버 없이):

```powershell
flutter pub get
flutter run -d chrome --dart-define=MOCK_MODE=true
```

실제 백엔드 연결(기본값):

```powershell
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8080/api --dart-define=WS_BASE_URL=ws://localhost:8080/ws-chat
```

## 백엔드 연동 문서

- `docs/backend_todo.md`: 백엔드 할 일 한눈에 보기
- `docs/ai_pick_api.md`: AI 픽·알림 명세
- `docs/payment_api.md`: 결제 명세
- `BACKEND_CONNECTION_CHECKLIST.md`: 연결할 때 확인할 항목

## 참고

- `flutter analyze`의 `info`는 컴파일 오류가 아니에요.
- Mock 모드 전용 기능(데모 로그인 버튼 등)은 기본 빌드에서 빠져요.
