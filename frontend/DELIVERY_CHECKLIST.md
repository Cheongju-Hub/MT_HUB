# 청주 HUB 프론트엔드 — 10/11 작업 범위

## 구현 화면
- 앱 시작 분기: 첫 실행은 온보딩, 이후 로그인, 저장된 세션은 홈으로 이동
- 온보딩: 3개 소개 화면 및 건너뛰기/시작하기
- 로그인: 이메일/비밀번호 검증, API 서비스 인증 호출, 세션 저장
- 회원가입: 이름/이메일/비밀번호 확인/필수 약관 검증, API 서비스 가입 호출
- 홈: 청주 HUB 브랜딩, 5개 카테고리, 서비스 검색 진입, 역매칭 견적 요청 CTA, 추천 펜션, 모집 게시글
- 탐색: 서비스/견적 게시글 전환, 카테고리 필터, 검색어, 정렬, 무한 스크롤
- AI 픽: 인원/기간/지역/카테고리/요청 조건 선택, 조건별 서비스 점수화, 결과, 견적 요청 초안 전달

## 실행
화면 흐름 확인(개발용 데이터):
```powershell
flutter pub get
flutter analyze
flutter run -d chrome
```

실제 백엔드 연결(백엔드가 localhost:8080에서 실행 중일 때):
```powershell
flutter run -d chrome --dart-define=MOCK_MODE=false --dart-define=API_BASE_URL=http://localhost:8080/api --dart-define=WS_BASE_URL=ws://localhost:8080/ws-chat
```

## 참고
- `flutter analyze`에서 `info`만 나오면 컴파일 오류와는 다릅니다.
- 백엔드 API/응답 필드/CORS 설정에 따라 실제 연동 확인이 필요합니다.
- AI 픽은 현재 서비스 목록을 조건 기반으로 점수화하는 프론트엔드 추천이며, 별도 AI 서버 API 호출은 아직 없습니다.
