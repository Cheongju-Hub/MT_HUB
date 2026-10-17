# 청주 HUB 프론트엔드 점검표

## 화면 확인 (서버 없이)

```powershell
flutter pub get
flutter run -d chrome
```

기본 설정은 화면 작업을 위한 Mock 모드입니다. 로그인 화면의 개발용 데모 계정 또는 회원가입을 사용해 시작 화면 → 로그인/회원가입 → 홈 → 탐색 → AI 픽 흐름을 확인합니다.

## 실제 백엔드 연결

백엔드가 실행 중이고 API가 `http://localhost:8080/api`에 노출된 경우:

```powershell
flutter run -d chrome --dart-define=MOCK_MODE=false --dart-define=API_BASE_URL=http://localhost:8080/api --dart-define=WS_BASE_URL=ws://localhost:8080/ws-chat
```

실제 연결 확인 순서:

1. 회원가입 및 로그인 응답에 `name`, `email`, `token`, `userId`가 있는지 확인
2. 서비스 목록 `GET /services`가 배열을 반환하는지 확인
3. 견적 요청 `GET /posts` 및 견적 조회가 실제 서버 데이터와 일치하는지 확인
4. Chrome 개발자 도구 Network에서 CORS/401/404/500 오류 확인
5. 백엔드 카테고리 enum이 `ACCOMMODATION`, `BUS`, `EQUIPMENT`, `CATERING`, `ETC`와 일치하는지 확인

`MOCK_MODE=false`는 실제 백엔드 서버를 자동으로 만들어 주지 않습니다. 서버 주소, CORS 설정, API 경로와 JSON 필드가 맞아야 실제 연동됩니다.

## AI 픽 현재 상태

현재는 API에서 불러온 서비스 데이터를 지역·인원·선택 시설·리뷰 기준으로 정렬하는 규칙 기반 추천입니다. 실제 생성형 AI 또는 서버 측 추천 API는 연결되어 있지 않습니다. 실제 AI 추천 API가 제공되면 요청/응답 계약을 확인한 뒤 연결해야 합니다.
