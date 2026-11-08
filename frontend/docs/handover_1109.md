# 프론트엔드 인수인계 (2026-11-09 01:59 기준)

세션 시간이 짧아 정리만 하고 끝낸 상태입니다. 다음 세션은 이 문서의 "첫 할 일"부터 이어 가면 됩니다.

## 1. 현재 상태

- 작업 저장소: `C:\Users\hans\Downloads\MT_HUB`, 브랜치 `develop`, 최신 커밋 `56dd993`.
  프론트 마지막 변경은 `7bbe2bd`(Q169)와 `04dda2a`(연동 테스트 로그아웃이 설정한 서버 주소를 쓰도록).
- `Downloads\ch_114_final2`는 옛 zip 복사본입니다. 편집하지 않습니다.
- 11/8 마감 검증: CI Mock 72 통과, 실서버 경로(FakeBackend) 31 통과, small·large_text 장치 UI 오류 0, 웹·APK 릴리즈 빌드 성공.
- 기능 추가는 끝났고, 버그·사용성 수정만 합니다. 수정마다 `qa_backlog.md`에 Qnn 행을 남기고 배치 단위로 develop에 커밋·푸시합니다.

## 2. Q170 (커밋됨, 단일 테스트 통과, 전체 스위트 재실행은 아직)

01:56에 Q170 단일 테스트 통과를 확인하고 코드·테스트·backlog 행을 함께 커밋했습니다. 전체 Mock 스위트(72)와 실서버 경로(31)는 Q170 이후 다시 돌리지 않았습니다.

- `lib/screens/needs_form_page.dart`: 글(text) 타입 칸마다 `FocusNode`(`_fn`)를 두고, 다음 글 칸이 있으면 `textInputAction: next` + `onSubmitted`로 다음 칸에 포커스, 마지막 칸은 `done`. dispose에서 FocusNode 해제.
  배경: 출발지를 쓰고 키보드 "다음"을 누르면 키보드만 닫혀 도착지를 다시 눌러야 했음(Q166·Q167과 같은 키보드 계열).
- `test/qa/qa_flows_test.dart`: `흐름: 전세버스 요청서 출발지 → 도착지 다음 칸` 테스트 추가(첫 TextField에 입력 → `receiveAction(next)` → 둘째 TextField가 포커스인지 확인).

### 첫 할 일

```
cd C:\Users\hans\Downloads\MT_HUB\frontend
flutter test test/api_contract_test.dart test/toss_result_test.dart test/qa --dart-define=MOCK_MODE=true
```

- 통과하면 Q170은 끝. 실패하면 아래를 확인하고, 급하면 Q170 커밋을 되돌립니다.
- 실패하면 확인할 것:
  - 전세버스 요청서의 글 칸이 실제로 2개 이상인지(`_fields`에서 `NeedType.text` 개수). 1개뿐이면 다른 카테고리로 테스트를 바꾸거나 `done` 동작만 확인.
  - 폼이 스크롤이라 둘째 TextField가 화면 밖이면 `find.byType(TextField)`가 못 잡을 수 있음 → `tester.ensureVisible` 또는 `_fieldKeys`로 스크롤 후 확인.
  - small 화면 프로필에서도 통과하는지(`setUpQaView` 세 크기).

## 3. 그다음 (백엔드 연동과 무관한 UI/UX 후보, 우선순위 순)

1. 키보드·포커스 계열 일괄 점검(Q166·Q167·Q170 패턴): 로그인(이메일→비밀번호 "다음"), 사장님 서비스 등록 폼, 리뷰 시트 글 칸, 알림 키워드 입력. 같은 FocusNode 방식으로 맞추기.
2. 전체 Mock 스위트와 실서버 경로 스위트 재확인(`.github/workflows/frontend-ci.yml`의 두 명령). UI 변경 뒤에는 `build/qa/*/errors.txt`도 확인(라벨 못 찾아도 테스트는 통과함).
3. `demo_script.md`대로 에뮬레이터에서 손님·사장님 여정 1회 완주 → 어색한 문구·빈 상태·로딩 문구 정리(용어: 사장님/손님, 손님 화면은 제안·요청).
4. large_text 장치에서 긴 한글 잘림·버튼 터치 영역(44px) 재점검.
5. 서버가 켜지면(역할 밖이지만 가장 큰 미완): `curl https://capstone.minseok.page` 확인 → `flutter test test/backend_e2e_test.dart --dart-define=E2E=true --dart-define-from-file=config/prod.json`(28개) → `BACKEND_CONNECTION_CHECKLIST.md` 2-1 시연 시드. 깨지는 것만 고치기.

## 4. 알아 둘 것

- 그냥 `flutter test`는 QA 17개가 실패하는 게 정상(Mock 필요). CI 명령을 쓰기.
- 팀 열린 결정(변경 없음): 마감된 글의 PENDING 견적 처리, Vercel 배포는 김민석 커밋만(앱 결제용 `toss_pay.html` 배포 필요), 새 요청 알림 범위(키워드만), 자기 거래 서버 차단 없음. 상세는 `frontend_closeout_1107.md`, `backend_todo.md`.
- 일정: 11/9–10 오프라인 테스트, ~11/14 버그픽스, 11/17 최종 발표, 11/24 전시.

## 5. 11/9 진행 (같은 날 이어서)

서버(capstone.minseok.page)는 켜져 있었고(/api/health 401), 팀 통합 테스트 중이라 API 계층(`api_service.dart`)은 건드리지 않고 화면만 고쳤습니다. 커밋마다 CI 두 명령 통과 + `build/qa/*/errors.txt` 0건 확인.

| 묶음 | 커밋 | 내용 |
|---|---|---|
| Q170 확인 | — | 전체 Mock 스위트 통과로 Q170 마무리 |
| Q171–Q172 | `8ec5d10` | 여러 칸 폼 키보드 "다음" 이동(사장님 서비스·옵션, 요청 수정, 견적, 회원정보·비밀번호), 견적 요약 줄 머리 구분점 |
| Q173–Q175 | `09e6e3a` | 큰 글씨 한글 끝 글자 떨어짐(`core/korean_text.dart` `keepWords`), 사장님 빈 화면 안내, 알림 키워드 중복 |
| Q176–Q177 | `1b72786` | 사장님 빈 화면 안내 줄바꿈, 마이 메뉴 0 배지 숨김 |
| Q178–Q180 | `de9cd99` | 결제 동의 문구 줄바꿈, 확인 창 흰 배경 통일(dialogTheme), 밀어서 마감 아이콘 자물쇠 |
| Q181 | `741ca2c` | 홈 불러오기 실패 안내 말투, 탭을 옮기면 앞 탭 스낵바 닫기(액션 스낵바는 저절로 안 닫힘) |
| Q182 | `4338d06` | 탐색 카드 찜 하트 48×48, 요청 상세 정렬 높이 44 |
| Q183 | `f68e604` | 홈 알림 종·프로필 동그라미, 마이 설정 누르는 영역 48×48 (보이는 크기·위치는 그대로), `qa_semantics_test`에 48 이상 확인 추가 |
| e2e | `93b4d61` | 운영 서버 e2e 28개 통과. 테스트만 수정: 로그인 분당 한도(IP당 30) 안으로 속도 맞춤, 서버 PG가 TOSS면 결제 승인·리뷰는 건너뜀 |
| Q184–Q188 | `7571ede` | 에뮬레이터(Mock APK)로 시연 대본 1~4 완주하며 발견: 서비스 상세 "주요 시설" 칩(GridView 위 빈칸 → Wrap), 전체 화면 상세에서 스크롤하면 상태 표시줄과 글자가 겹침(`StatusBarScrim`), 수락 완료 창 "요." 줄 끊김, 리뷰 쓴 예약에 "리뷰 작성함" 표시, AI 픽 입력 예시 줄바꿈 |
| Q189–Q194 | `49e1a03` | 에뮬레이터를 작은 폰(360×640dp)+글씨 1.3배로 바꿔 손님·사장님 화면 확인: 견적 시트 취소·제출 버튼이 스크롤 안쪽에 숨음 → 아래 고정, 제안 카드 사장님 이름이 자리가 있는데도 "의림지…"로 잘림(Flexible과 Spacer가 폭을 반씩 나눔), 결제 약관 줄이 넘쳐 "보기"와 겹침 → 줄바꿈·"보기" 누르는 영역 확대, 결제 수단 "신용·체크…" 잘림 → 글자 축소, 리뷰 시트가 키보드에 가려 넘침 → 스크롤(`qa_core_flow_test`에 키보드 상황 확인 추가), 끝 글자 떨어짐(홈 푸터, 견적 설명 안내, 수락 안내, 영수증 상품명, 리뷰 시트 안내) |
| Q195–Q199 | `9d3e730` | 같은 조건으로 나머지 화면: 사장님 서비스 등록·옵션 추가 시트와 요청 수정 시트도 버튼(과 입력 오류)을 아래 고정, 서비스 등록 시트가 상태 표시줄 밑까지 올라감 → 높이 90%, 내 서비스 카드 제목 "청주 숲속 …" → 두 줄, 알림 제목 잘림·"도착했어/요!" → 두 줄·단어 줄바꿈, 비슷한 서비스 제목 두 줄, 예약 시트 "예약하고 결제/하기" 버튼 글자 꺾임 → 한 줄로 축소 |
| Q200–Q204 | `abb6390` | QA 하네스에 `QA_DEVICE=small_large`(360×640 + 글씨 1.3배) 추가 → 전체 QA를 돌려 찾음: **가입 직후 환영 화면이 넘쳐 "SPACE HUB 시작하기" 버튼이 화면 밖**(새 손님이 막힘) → 안내만 스크롤·버튼 고정, 탐색 카드 정보 칸 116 고정이라 칩·가격 17px 잘림 → 내용이 길면 카드가 늘어남, 내 요청 카드 칩 줄 오른쪽 넘침 → 줄바꿈, 요청 상세 "최저 … / 예산 …" 줄 넘침 → 줄바꿈, 요청 폼 제목 "제안/해요". 하네스 `tapText`는 글자가 아직 안 그려졌으면 보이는 목록을 내려 찾음 |
| Q205–Q208 | `dd88c5d` | 글씨 1.6배(최신 안드로이드 큰 글씨 설정 근처)로 전체 QA를 임시로 돌려 찾은 넘침: 로그인 화면 로고 줄(데모 버튼과 겹침)·"이미 계정이 있나요? 이메일로 로그인" 줄, 홈 첫 요청 시작 버튼 높이 58 고정, 요청 보드 카드 "예산보다 …% / 예산 …" 줄. 고친 뒤 1.6배에서도 overflow 0 |
| Q209 | `1459dd5` | 탐색 카드 제목 끝 글자 떨어짐("케이터/링") → 검색어가 없을 때만 단어 단위 줄바꿈(검색어 강조는 글자 위치를 쓰므로 그대로). 테스트 3곳 `keepWords`로 맞춤 |
| Q210 | (이 커밋) | 웹(노트북 1280×800)에서 폰 화면이 가로로 늘어나 카드·버튼이 끝에서 끝까지 퍼짐 → 폭 600 넘으면 가운데 480 폭으로 모으고 시트·창도 그 안에서 열림(`main.dart` builder, 폰은 그대로). QA 하네스에 `QA_DEVICE=web` 추가, 전체 통과 |

운영 서버 e2e (11/9):
- 28개 통과, 그중 결제 승인·리뷰 2개는 Toss 연결이라 건너뜀(실제 결제창은 앱에서 테스트 키로 확인).
- 홈 목록 조회가 운영 서버에서 2.6초(요청 약 46회): 게시글마다 견적, 서비스마다 리뷰를 따로 부르는 구조. 목록 응답에 제안 수·최저가·평점을 같이 주면 줄일 수 있어 백엔드와 상의할 거리.
- 테스트가 만든 `e2e-…@test.com` 데이터는 발표(11/17) 전에 `test/cleanup_e2e.sql`로 정리(운영 DB 접근 가능한 팀원).
- 실행 결과를 파일로 남길 때 PowerShell 5.1은 한글이 깨지므로 `[Console]::OutputEncoding = [Text.Encoding]::UTF8;`을 앞에 붙인다(파일은 UTF-16).

알아 둘 것:
- `keepWords` 글자는 `find.textContaining`으로 못 찾습니다. QA 하네스 `tapText`는 `findTextLoose`(U+2060 무시)를 쓰고, 직접 찾을 때는 `find.textContaining(keepWords('...'))`.
- 홈에서 여는 요청 상세는 탭 안(SafeArea 아래)이라 상태 표시줄과 안 겹치고, `Navigator.push`로 여는 상세(서비스 상세, 알림에서 여는 요청 상세)만 겹칩니다. `StatusBarScrim`은 위 여백이 0이면 아무것도 그리지 않습니다.
- 작은 폰·큰 글씨 에뮬레이터 설정: `adb shell wm size 720x1280; adb shell wm density 320; adb shell settings put system font_scale 1.3` (되돌리기: `wm size reset; wm density reset; font_scale 1.0`). 에뮬레이터는 소프트 키보드가 안 떠서 키보드 상황은 위젯 테스트(`tester.view.viewInsets`)로 확인.
- 다음 후보: 서버가 켜져 있을 때 시드 데이터로 실서버 시연 리허설(수락·결제는 하지 말 것). 작은 폰·큰 글씨 점검은 주요 화면을 다 봤음(요청 수정 시트는 마감 전 요청이 필요해 코드로만 고침).
- 화면을 고친 뒤에는 기본 CI 두 명령에 더해 `flutter test test/qa --dart-define=MOCK_MODE=true --dart-define=QA_DEVICE=small_large --timeout 90s`도 돌리고 `build/qa/*_small_large/errors.txt`를 확인(릴리스 APK에서는 overflow가 줄무늬 없이 잘리기만 해서 눈으로 놓치기 쉬움).
