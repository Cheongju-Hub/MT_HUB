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
| Q183 | (이 커밋) | 홈 알림 종·프로필 동그라미, 마이 설정 누르는 영역 48×48 (보이는 크기·위치는 그대로), `qa_semantics_test`에 48 이상 확인 추가 |

알아 둘 것:
- `keepWords` 글자는 `find.textContaining`으로 못 찾습니다. QA 하네스 `tapText`는 `findTextLoose`(U+2060 무시)를 쓰고, 직접 찾을 때는 `find.textContaining(keepWords('...'))`.
- 다음 후보: 에뮬레이터에서 시연 대본 1회 완주, 서버가 켜져 있으면 e2e 28개(`backend_e2e_test.dart`).
