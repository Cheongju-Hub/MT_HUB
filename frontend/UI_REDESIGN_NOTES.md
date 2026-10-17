# SPACE HUB UI 개편 메모

> 10/11 개편 당시 메모예요. 현재 화면 구성은 `DELIVERY_CHECKLIST.md`, 백엔드 할 일은 `docs/backend_todo.md`를 봐 주세요.

## 바뀐 화면 (사용자 흐름)
홈(카테고리 5개) → 카테고리(시세 + 5가지 정렬) → 조건 올리기(카테고리별 항목) → 탐색 > 내 요청(제안 도착)
AI픽: 한 줄로 적으면 카테고리/조건을 정리해 조건 올리기 화면에 미리 채워줌

## 새로 추가된 파일
- lib/models/reverse_data.dart   카테고리 메타, 카테고리별 선택 항목(kNeedSpecs), 시세 목록(kListings), 포맷 헬퍼
- lib/screens/category_page.dart 시세 막대 + 정렬(인기/최신/높은가격/낮은가격/가까운순) + 시세 카드
- lib/screens/needs_form_page.dart 카테고리별 조건 화면 + 카테고리 선택 시트

## 다시 쓴 파일
- lib/screens/main_page.dart (홈), search_page.dart (탐색=요청 보드), ai_pick_page.dart
- lib/screens/main_navigation.dart (요청 등록 후 처리, 하단바, Mock 제안 시뮬레이션)
- lib/core/theme.dart (색상 값만 변경, 상수 이름은 유지)

## 항목을 바꾸고 싶을 때
카테고리별 선택 항목은 reverse_data.dart 의 kNeedSpecs 만 고치면 화면이 따라 바뀜.
시세 목록은 kListings (🔄 API 연동 시 교체).

## Mock 동작
Mock 모드에서 요청을 올리면 4/9/16초 뒤에 제안 3건이 도착함 (main_navigation.dart 의 _simulateBids).
AI픽 파서는 규칙 기반 데모 (ai_pick_page.dart 의 _parse) — 실제 AI API 연결 지점.
