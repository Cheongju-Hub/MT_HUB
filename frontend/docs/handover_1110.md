# 프론트엔드 방향 점검 + 인수인계 (2026-11-10 10:30 기준)

다음 세션(사람이든 Claude든)은 이 문서 하나로 시작하면 됩니다. 과거 상세 기록은 `handover_1109.md`(Q170–Q257), `frontend_closeout_1107.md`, `qa_backlog.md`에 있고, 여기서는 **지금부터 발표(11/17)·전시(11/24)까지 무엇을 어떤 순서로 할지**만 적습니다.

## 0. 한 줄 결론

**코어 방향은 맞고, 전면 수정은 하지 않습니다.** 역매칭 장터(손님이 조건을 올리면 사장님이 먼저 가격을 보냄)의 손님·사장님 여정은 기능·화면·자동 검증까지 완성됐습니다. 대신 **작업의 종류를 바꿉니다**: 11/10까지는 화면 다듬기(Q170–Q257)였고, 지금부터는 **발표 당일에 실서버·실제 폰에서 안 깨지게 만드는 일**만 합니다. 새 화면·새 애니메이션·리팩터링은 하지 않습니다.

## 1. 방향 점검 결과

| 물음 | 판단 | 근거 |
|---|---|---|
| 앱이 목표(사람들이 즐겁게 쓰는 역매칭 장터)에 맞게 만들어졌나 | **맞음** | 손님: 요청 → 제안 비교(최저가·1인당·평점·사진) → 채팅 → 수락 → 결제 → 리뷰. 사장님: 맞는 요청 → 견적(경쟁 상황 표시) → 채팅 → 받은 예약 확정. 두 여정이 Mock과 실서버 경로 자동 테스트로 매번 확인됨 |
| 구조를 바꿀 이유가 있나 | **없음** | 화면 17개·위젯 9개·API 계층 1개(`api_service.dart`, Mock/실서버 분기). 큰 파일(`my_page` 2.1k, `main_page` 1.8k, `api_service` 2.1k)이 있지만 동작에 문제가 없고, 발표 7일 전 분리는 이득보다 위험이 큼. 전시 뒤에 해도 됨 |
| 남은 위험은 어디에 있나 | **코드 밖** | 서버 켜짐 여부, 시드 데이터 날짜, 실제 폰 미검증, 팀원 커밋에만 도는 Vercel 배포. 아래 3절이 이것만 다룸 |
| 지금까지 한 다듬기(Q234–Q257)는 과했나 | **첫인상 쪽은 적절, 큰 글씨 쪽은 충분** | 사진·축하·온보딩·웹 소개는 발표 화면에 바로 보임. 작은 폰·큰 글씨·키보드 검사는 자동 테스트로 묶여 있어 더 손댈 필요 없음 |

## 2. 지금 상태 (11/10 10:30)

- 저장소 `C:\Users\hans\Downloads\MT_HUB`, 브랜치 `develop`, 최신 `6424005`(Q257). 작업 폴더 깨끗함. `Downloads\ch_114_final2`는 옛 zip, 편집 금지.
- 자동 검증(모두 통과, 11/10): Mock 흐름 79(+28 건너뜀), 실서버 경로 34, 작은 폰·큰 글씨(`small_large`) 52, 가장 큰 글씨(`xl`) 52, 웹 크기 통과. GitHub Actions CI에 xl 단계 추가됨(PR·수동 실행 때만 돎).
- 운영 서버 `https://capstone.minseok.page/api/health` → 401(켜져 있음, 11/10 10:20). 시드 데이터는 11/9에 넣음(서비스 15·요청 8·제안). 결제 페이지 `https://mthubtest.vercel.app/toss_pay.html` → 200(배포돼 있음).
- 실제 폰: **아직 한 번도 안 봄.** 에뮬레이터(x86_64)로만 확인. 11/10 새벽 에뮬레이터가 과부하로 멈춰 지금은 꺼져 있음.
- 이 PC: 여유 메모리 2GB, Defender 검사로 `flutter analyze` 3~7분, 전체 테스트 10분 이상. 테스트는 묶어서 한 번에, 백그라운드로.

## 3. 지금부터 할 일 (순서대로, 끝난 것은 ✅ 표시)

### A. 실서버 리허설 — 가장 먼저, 서버가 켜져 있을 때

1. 운영 빌드: `flutter build apk --release --split-per-abi --dart-define-from-file=config/prod.json` → `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`를 **실제 안드로이드 폰**에 설치(에뮬레이터용은 `--target-platform android-x64`).
2. `docs/demo_script.md` 1단계(손님 `demo-guest-1`)·2단계(사장님 `demo-host-2`)를 폰에서 **조회만** 해 봄. 3단계(수락·결제)는 **하지 말 것** — 되돌릴 수 없어 발표에서 같은 흐름을 못 보여줌. 3단계 리허설은 Mock 빌드(`config/mock.json`)로.
3. 볼 것: 로그인 직후 홈이 2~3초 안에 뜨는지(홈 조회가 요청 46회·2.6초 — 느리면 4-1 참고), 서비스 사진이 보이는지, 제안 카드 사진·채팅 아바타 사진, 앱 시작 화면 깜빡임(Android 12+ 흰 화면 → 파란 화면이면 4-3), 글자 잘림.
4. 문제가 나오면 `handover_1109.md` 표 형식으로 Qnn 행을 **이 문서 5절**에 적고 고침. 고친 뒤 CI 두 명령 + `small_large` 한 번.

### B. 시연 데이터 — 11/14~15에

1. 요청 날짜는 시드 실행일 기준 상대 날짜라 오래 두면 "마감"으로 보임. **11/14~15에 한 번 더** `flutter test test/tools/seed_demo_data_test.dart --dart-define=SEED=true --dart-define-from-file=config/prod.json`(같은 것은 건너뜀). 실행 옵션 이름은 파일 머리 주석 확인.
2. 운영 DB에 남은 e2e 찌꺼기(서비스 "e2e 펜션" 3곳)는 API로 못 지움 → **백엔드(연휘)가 `test/cleanup_e2e.sql` 실행**. 팀 채팅에 한 번 더 요청.
3. 발표에서 수락·결제한 요청은 끝난 상태로 남음 → 전시(11/24) 전에 손님 계정으로 새 요청을 올리거나 재시드.
4. 리뷰·평점을 시드하려면 서버 `PAYMENT_PROVIDER=mock`으로 잠시 바꿔야 함(토스면 결제 승인이 안 돼 리뷰 못 넣음). 백엔드와 상의.

### C. 발표 장비

1. 웹 시연은 폭 1100 이상 화면에서 왼쪽 소개 + 오른쪽 폰 모양(Q255). 프로젝터 해상도가 낮으면(폭 < 1100) 폰 화면만 뜸 — 정상.
2. 손님·사장님은 **다른 브라우저(또는 시크릿 창)**. 같은 브라우저 두 탭은 로그인이 겹침.
3. 앱 결제창은 Vercel의 `toss_pay.html`을 씀. Vercel 배포는 김민석 커밋에만 돎 → 발표 전 `https://mthubtest.vercel.app/toss_pay.html`이 200인지 확인(지금은 200).

### D. 하지 않을 것 (발표 전)

- 새 기능, 새 화면, 애니메이션 추가, 큰 파일 분리, 패키지 업그레이드, Flutter 채널 변경.
- 백엔드 미구현 항목(비밀번호 재설정, FCM 푸시) 대체 구현.
- Android 12 시작 화면(`values-v31`) 설정 — 실제 폰에서 깜빡임이 **보일 때만**(4-3).

## 4. 알려진 위험과 대응

| # | 위험 | 대응 |
|---|---|---|
| 4-1 | 홈 조회 느림(게시글마다 견적, 서비스마다 리뷰를 따로 불러 요청 46회·2.6초) | 지금은 스켈레톤이 가려 줌. 더 느리면 백엔드에 목록 응답에 `quoteCount`·`lowestPrice`·`avgRating` 포함을 요청(`backend_todo.md`에 추가). 프론트 임시 대응: `api_service.dart` `fetchPosts/fetchServices`의 `Future.wait`를 유지하되 홈에서는 상위 8건만 상세 조회 |
| 4-2 | 서버가 꺼짐(비용 절약으로 자주 끔) | 15초 안에 "서버 응답이 늦어지고 있어요" + 다시 시도. 발표 당일 아침에 켜 달라고 백엔드에 요청. 최악은 Mock 빌드(`config/mock.json`)로 시연 — 데이터·화면 동일, 결제는 앱 안에서 바로 끝남 |
| 4-3 | Android 12+ 앱 시작 때 흰 화면 → 파란 화면 깜빡임(미검증) | 실제 폰에서 보이면 `android/app/src/main/res/values-v31/styles.xml`(+`values-night-v31`)에 `LaunchTheme`의 `android:windowSplashScreenBackground=#2B50FF`, `windowSplashScreenAnimatedIcon=@mipmap/ic_launcher` 추가. 11/10에 만들었다가 에뮬레이터 멈춤으로 검증 못 해 되돌림 |
| 4-4 | Hero·색종이·등장 애니메이션이 저사양 폰에서 끊김 | 모두 "움직임 줄이기" 접근성 설정이면 자동 생략. 끊기면 `EntranceFade`/`ConfettiBurst`를 쓰는 곳(main_page, post_detail, chat_room, checkout, main_navigation)에서 위젯만 빼면 됨 — 데이터 흐름과 무관 |
| 4-5 | 시드 요청 날짜 경과로 "마감" 표시 | 3-B-1 |
| 4-6 | Vercel 배포가 다른 사람 커밋에서 실패 | 무해함(김민석 커밋에서만 성공). `toss_pay.html`이 바뀌지 않는 한 영향 없음 |

## 5. 11/10 10:30 이후 수정 기록

| 묶음 | 커밋 | 내용 |
|---|---|---|
| 점검 11/11 | – | 실서버 조회 리허설(실기기·adb 없어 API로 대신, 조회만): 손님 demo-guest-1 요청 "경영학과 MT 30명"(11/25~26, 모집중)·채팅방 2·예약 0 → 발표·전시 때 마감으로 안 보임. 시연 서비스 3곳 사진 있음. **남은 것**: demo-host-2 키워드 알림 `MT` 없음(앱 마이 > 알림 설정에서 직접 추가 — 자동 추가는 권한 거부), "e2e 펜션" 3곳 그대로(백엔드 `cleanup_e2e.sql`) |
| Q258 | 이 커밋 | 요청서 인원·예산·이용 시간 슬라이더 양옆에 −/+ 버튼(48×48, 끝값이면 흐림). 슬라이더만으로는 "31명"처럼 정확한 값을 맞추기 어려웠음. `qa_flows_test` 카테고리 흐름에 + 한 번 → 31명 확인 |
| Q259 | 이 커밋 | 결제 화면 최종 금액 아래 "20명 · 1인 약 ₩40,000", 결제 완료 화면에 "N명이 나누면 1인 ₩…" + **회비 안내 복사**(단톡방용 문구: 제목·상품·업체·일정·총액·1인 금액, 100원 단위 올림). 단체 예약은 총무가 결제하고 회비를 나눠 걷기 때문. `qa_core_flow_test`에 확인 추가 |

## 6. 작업 규칙 (다음 Claude에게)

- 답은 한국어, 짧고 쉬운 말. 묻지 말고 판단해서 진행, 막힐 때만(권한·팀 결정) 한 줄로 요청.
- 사용자 지시(11/10): "큰 근육 위주 — 딱 봤을 때 잘 만든 앱처럼 느껴지는 요소". 발표 전 기준으로는 **실서버·실제 폰에서 안 깨지는 것**이 가장 큰 근육.
- 커밋: `git -c user.name=hans -c user.email=0214gxqs@gmail.com commit`, 메시지 끝에 `Co-Authored-By: Claude …`, develop에 바로 push. 커밋 전 CI 두 명령 통과 필수:
  - Mock: `flutter test test/api_contract_test.dart test/toss_result_test.dart test/search_keywords_test.dart test/qa --dart-define=MOCK_MODE=true --timeout 150s`
  - 실서버 경로: `flutter test test/api_failure_test.dart test/chat_socket_reconnect_test.dart test/qa/qa_error_states_test.dart test/qa/qa_real_flow_test.dart --timeout 150s`
  - 화면을 고쳤으면 `flutter test test/qa --dart-define=MOCK_MODE=true --dart-define=QA_DEVICE=small_large --timeout 180s`도.
- API 계층(`lib/services/api_service.dart`)의 네트워크 로직은 건드리지 않음(팀 통합 중). 화면·문구·Mock 데이터만.
- `dart format`을 파일 전체에 돌리지 말 것(수작업 정렬, 200자). Git Bash `sed`로 여러 줄 삽입(`a\`/`i\`)하면 한 줄로 뭉개짐 → 여러 줄은 Edit 도구로.
- `keepWords`가 들어간 글자는 `find.text`로 못 찾음 → 테스트에서는 `findTextLoose`.
- 키보드가 버튼을 가리는지는 `expectAboveKeyboard(tester, '버튼', '샷이름', focus: 입력칸)`(qa_harness).
- 에뮬레이터: `Medium_Phone_API_37.0`, `-dns-server 8.8.8.8`, 시간대 `adb shell service call alarm 3 s16 Asia/Seoul`. 운영 APK(버전코드 4001)가 깔려 있으면 Mock APK는 지우고 설치.
- 이 PC가 느릴 때(여유 메모리 2GB): analyze·test는 묶어서 백그라운드로, 결과 파일을 기다렸다 읽기.

## 7. 팀에 보낼 메시지 (복사용)

> 프론트 상태: 기능·화면 완료, 자동 테스트 전부 통과(11/10). 발표 전 부탁 3가지.
> 1) 운영 DB에서 `frontend/test/cleanup_e2e.sql` 한 번 실행(서비스 "e2e 펜션" 3곳이 API로는 안 지워져요).
> 2) 11/14~15에 시연 데이터 재시드 같이 확인(요청 날짜가 지나면 마감으로 보여요). 리뷰·평점까지 넣으려면 그때만 `PAYMENT_PROVIDER=mock`.
> 3) 발표 당일 아침 서버 켜 두기. 꺼지면 Mock 빌드로 시연합니다.
> (후속) 홈 목록 응답에 제안 수·최저가·평점을 같이 주면 홈이 2.6초 → 1초 안으로 줄어요.
