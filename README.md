# Space-Hub백엔드

- Java 17, Spring Boot 3.4.4, Gradle
- PostgreSQL 17, Flyway (스키마 관리)
- JWT 기반 stateless 인증, 카카오/네이버/구글 OAuth 로그인
- STOMP over WebSocket 실시간 채팅
- OpenAI(`gpt-4o-mini`)를 이용한 자연어 추천 매칭
- 업로드 이미지는 로컬 디스크 또는 AWS S3

## 빠른 시작

필요한 것: JDK 17, PostgreSQL 17

```bash
# 1. 빈 DB 생성 (최초 1회)
createdb -U postgres mt_hub

# 2. 실행 — Flyway가 전체 스키마를 만든 뒤 앱이 시작됩니다
./gradlew bootRun
```

환경변수를 하나도 설정하지 않으면 `localhost:5432/mt_hub`(계정 `postgres`/`1234`)에 접속하고 포트 `8080`으로 뜹니다.

- Swagger UI: `http://localhost:8080/swagger-ui/index.html`
- 테스트: `./gradlew test` (유닛 테스트, HTTP부터 DB까지 통과시키는 통합 테스트, 앱 기동 검증이 함께 실행되므로 로컬 DB가 필요합니다. 통합 테스트는 끝나면 롤백됩니다)
- 프론트 연동 테스트: 백엔드를 `AUTH_RATE_LIMIT_ENABLED=false`로 띄운 뒤 (테스트가 같은 IP에서 로그인을 대량으로 하므로 IP별 한도를 꺼야 합니다) `cd frontend && flutter test test/backend_e2e_test.dart --dart-define=E2E=true`. 앱이 쓰는 API 코드와 소켓 코드를 그대로 실행해서 요청/응답 형식이 맞는지 확인합니다. 개발 DB에 `e2e-*` 계정이 남으므로 끝나면 `frontend/test/cleanup_e2e.sql`로 지우세요.

## 패키지 구조

`src/main/java/com/example/mthub/` 아래에 기능별로 나뉘어 있습니다.

| 패키지 | 역할 |
|---|---|
| `user`, `auth`, `oauth` | 회원가입/로그인, 내 정보, JWT 필터, 소셜 로그인 |
| `service` | 호스트 서비스와 옵션(가격, 수용 인원) 등록, 이미지 업로드 |
| `post`, `postdraft` | 견적 요청 게시글과 임시저장 |
| `quote` | 호스트의 견적 제안, 수락 시 확정 예약 생성 |
| `reservation` | 즉시 예약, 확정, 결제(목업), 취소 |
| `chatroom`, `websocket` | 채팅방, 메시지, STOMP 설정 |
| `review`, `wish`, `notification` | 리뷰, 찜, 알림 |
| `matching` | 자연어 추천 매칭 (GPT 파싱, 점수 계산, 호스트 알림) |
| `common` | 공통 응답(`ApiResponse`), 예외 처리, 파일 저장소, Swagger, CORS |

공통 규칙:
- 모든 응답은 `ApiResponse<T>`로 감싸고, 오류는 `ErrorCode`와 `CustomException`을 `GlobalExceptionHandler`가 처리합니다.
- 인증이 필요한 컨트롤러는 `@AuthenticationPrincipal Long userId`로 로그인한 사용자 ID를 받습니다.

## API 개요

모든 경로는 `/api` 아래입니다. 자세한 요청/응답은 Swagger UI를 참고하세요.

| 경로 | 설명 |
|---|---|
| `/users` | 회원가입, 로그인, 내 정보 조회/수정, 비밀번호 변경, 알림 설정 |
| `/auth` | 액세스 토큰 갱신(`/refresh`), 로그아웃(`/logout`) |
| `/oauth` | 카카오/네이버/구글 로그인 콜백 |
| `/services` | 서비스 CRUD, 옵션 추가와 옵션 상세(`/{id}/options/{optionId}`), 사진 여러 장 등록·삭제·순서 변경 ([docs/service-option-images-and-detail.md](docs/service-option-images-and-detail.md)) |
| `/posts`, `/post-drafts` | 견적 요청 게시글, 임시저장 |
| `/quotes` | 견적 제안과 수락 |
| `/reservations` | 예약 생성, 내 예약, 호스트 예약, 확정, 결제, 취소 |
| `/chatrooms` | 채팅방 목록, 메시지 조회/전송 (실시간은 WebSocket `/ws-chat`) |
| `/reviews`, `/wishes`, `/notifications` | 리뷰(호스트별 목록은 `?sort=LATEST` 또는 `RATING_DESC`, `RATING_ASC`), 찜, 알림 |
| `/keyword-alerts` | 새 견적 요청글 키워드 알림 등록/조회/삭제 (키워드가 들어 있는 새 요청글이 올라오면 알림) |
| `/matching` | 추천 매칭 검색 (`POST /search`), 호스트에게 관심 알림 (`POST /{id}/notify`) |

## 인증과 보안

- **토큰**: 로그인(`POST /api/users/login`, 소셜 로그인 포함)하면 짧게 쓰는 **액세스 토큰**(`token`, 30분)과 **리프레시 토큰**(`refreshToken`, 14일), 액세스 토큰의 유효 시간(`expiresIn`, 초)을 줍니다.
- **갱신**: 액세스 토큰이 만료되면 `POST /api/auth/refresh`(`{"refreshToken": "..."}`)로 새 토큰 묶음을 받습니다. 리프레시 토큰은 한 번 쓰면 새 것으로 교체되고, 이미 교체된 토큰이 시간이 지난 뒤 다시 쓰이면 탈취로 보고 그 로그인 전체를 폐기합니다. 서버에는 토큰 원문이 아니라 SHA-256 해시만 저장합니다(`refresh_tokens` 테이블).
- **로그아웃**: `POST /api/auth/logout`(`{"refreshToken": "..."}` + `Authorization` 헤더). 리프레시 토큰을 폐기하고, 쓰던 액세스 토큰도 만료 전에 바로 쓸 수 없게 합니다. 서버가 여러 대면 액세스 토큰 차단은 서버마다 따로 기억하므로 최대 30분 안에 풀립니다(리프레시 토큰은 DB에서 폐기되어 새 토큰은 받을 수 없습니다).
- **비밀번호 변경**(`PATCH /api/users/me/password`): 다른 기기의 로그인은 모두 끊고, 응답으로 새 토큰을 줘서 지금 기기는 계속 씁니다.
- **무차별 대입 방어**: 한 계정(이메일)에서 10분 안에 로그인에 5번 실패하면 맞는 비밀번호도 10분간 막습니다(성공하면 초기화). 이메일이 없는 경우와 비밀번호가 틀린 경우는 같은 응답(401, "이메일 또는 비밀번호가 올바르지 않아요")이고 응답 시간도 같게 맞춰서, 응답으로 가입 여부를 알 수 없습니다. 추가로 IP별 호출 한도(로그인 분당 30, 가입 시간당 60, 토큰 갱신 분당 60)를 넘으면 429를 줍니다. 클라이언트 IP는 프록시(인그레스) 뒤에서 `X-Forwarded-For`를 읽어 계산하며 내부 프록시가 보낸 값만 믿습니다.
- **실시간 채팅 권한**: 소켓은 연결할 때 JWT를 검증하고, 구독할 때도 권한을 확인합니다. 채팅방(`/topic/chatrooms/{id}`)은 그 방의 참여자만 구독할 수 있고, 내 개인 큐(`/user/queue/messages`, `/user/queue/notifications`) 외의 주소는 구독할 수 없습니다. 보내기는 채팅 전송 주소(`/app/chatrooms/{id}/messages`)만 허용합니다. 소켓 연결은 한 번 인증하면 이어지므로, 로그아웃할 때 프론트가 연결을 끊습니다.
- **소셜 로그인 결과 전달**: 콜백 페이지가 토큰을 `FRONTEND_ORIGINS`에 적은 주소로만 `postMessage`합니다. 설정하지 않으면 예전처럼 모든 주소로 보내므로(다른 사이트가 로그인 팝업을 열어 토큰을 가로챌 수 있음) 배포에서는 반드시 프론트 주소를 설정하세요. 소셜 계정의 이름 등 외부에서 온 값은 스크립트나 HTML로 해석되지 않게 이스케이프합니다.
- **`JWT_SECRET`**: 32바이트 이상이어야 서버가 시작됩니다. 저장소에 공개된 기본값을 쓰면 시작할 때 경고하니, 배포에서는 새 값으로 설정하세요.
- 아직 없는 것: 역할(Role) 기반 인가(관리자 등), 비밀번호 재설정, 로그인 알림/기기 목록.

## 카테고리와 가격 기준

| 값 | 이름 | 옵션 가격의 의미 | 예상 총액 계산 |
|---|---|---|---|
| `PENSION` | 펜션 | 객실 1개, 1박 | 가격 × 박수 × 필요한 객실 수 |
| `CHARTER_BUS` | 전세 버스 | 차량 1대, 1일 | 가격 × 일수 × 필요한 대수 |
| `RESTAURANT` | 음식점 | 1인당 | 가격 × 인원 |
| `WORKSHOP` | 워크숍 | 1일 대관 | 가격 × 일수 |
| `PARTY_ROOM` | 파티룸 | 1일 대관 | 가격 × 일수 |

- 가격 기준(`PriceBasis`)은 카테고리마다 코드에 고정돼 있습니다. 서비스를 등록할 때 옵션 가격을 이 기준에 맞춰 입력해야 합니다.
- 필요한 객실/차량 수는 `ceil(인원 / 옵션 수용 인원)`입니다. 날짜가 없으면 1박(1일), 인원이 없으면 1명으로 봅니다.
- `PENSION`은 `LODGING` 그룹에 속합니다(`CategoryGroup`). "숙소", "숙박"처럼 포괄적으로 검색하면 이 그룹에 속한 카테고리를 모두 대상으로 합니다.
- **새 카테고리 추가 방법**: `PostCategory`에 값을 추가하면서 그룹과 가격 기준을 지정하고, `posts`와 `host_services`의 카테고리 CHECK 제약을 바꾸는 Flyway 마이그레이션을 추가한 뒤(`V16` 참고), GPT 프롬프트(`OpenAiMatchParser`)에 설명을 한 줄 넣으면 됩니다.

> 현재 예약 금액(`Reservation.getPrice()`)은 옵션 가격 그대로이며 박수, 객실 수, 인원을 곱하지 않습니다. 추천 응답의 `estimatedTotal`과 실제 결제 금액이 다를 수 있습니다.

## 추천 매칭

`POST /api/matching/search`에 자유 문장(예: "다음주 금요일 가평 펜션 20명, 1인당 4만원, 바베큐")을 보내면 다음 순서로 처리합니다.

1. **GPT 파싱** (`OpenAiMatchParser`): 문장에서 지역, 날짜, 인원, 총예산, 카테고리, 시설 키워드를 JSON으로 추출합니다. 정의에 없는 카테고리 값은 `null`로 처리합니다.
2. **카테고리 필터**: 구체적인 카테고리를 말했으면 그 카테고리만, "숙소"처럼 포괄적으로 말했으면 `LODGING` 그룹만 후보로 남깁니다. 카테고리를 말하지 않았으면 전부 후보입니다.
3. **지역 필터**: 지역을 말했으면 그 지역의 서비스만 후보로 남깁니다. "가평"으로 찾으면 청주 서비스는 나오지 않습니다. 비교는 가장 구체적인 말(시/군) 기준이고, "충청북도"와 "충북", "가평군"과 "가평"처럼 표기가 달라도 같게 봅니다. "대전 근처"처럼 말해도 "대전"이라는 지역 이름으로만 비교합니다. 지역이나 날짜를 만족하지 못하는 서비스는 점수와 상관없이 항상 제외하고, 서비스에 지역이 비어 있으면 확인할 수 없어서 제외합니다.
4. **날짜 필터**: 검색에 날짜가 있으면, 그 기간과 겹치는 진행 중(대기/확정) 예약이 있는 옵션은 이용 불가로 보고, 이용 가능한 옵션이 하나도 없는 서비스는 점수와 상관없이 제외합니다. 숙박은 퇴실일을 점유하지 않고(10/15~10/17 예약이 있어도 10/17 입실 가능), 버스/대관/음식점은 종료일까지 점유합니다. 날짜가 없으면 이 필터는 적용하지 않습니다. 옵션 1개를 1단위로 보며, 같은 옵션이 여러 개인 경우(재고)는 아직 반영하지 않습니다.
5. **점수 계산** (`MatchService`): 카테고리 일치(+40, 미지정은 +10), 지역(+30), 수용 인원(+20), 예산 이내(+20, 초과 시 최대 -30), 시설 키워드(+8씩)를 더합니다. 펜션과 버스는 수용 인원이 모자라도 감점하지 않고(수량을 늘려 해결), 나머지는 -15점입니다. 점수가 0 이하이거나 옵션이 없는 서비스는 제외합니다. 리뷰는 점수에 더하지 않고, **조건 점수가 같은 서비스끼리만** 리뷰 점수(리뷰 수로 보정한 평점, `ReviewScore`)로 순서를 정합니다.
6. **응답**: 점수순 목록과 함께 서비스별 `estimatedTotal`(예상 총액), `estimatedPerPerson`(1인당), `priceBasis`(가격 기준)를 돌려줍니다. 또 서비스별로 `matchPercent`(사용자가 말한 조건 중 만족하는 비율, 0~100)와 `matchedKeywords`(만족하는 조건), `missedKeywords`(만족하지 못하는 조건)를 줍니다. 조건은 유형, 지역, 일정, 인원, 예산, 시설 키워드 하나하나이고, 시설은 "바비큐"와 "바베큐장"처럼 같은 뜻의 표기도 일치로 봅니다.
7. **알림**: 사용자가 고른 서비스의 호스트에게 `POST /api/matching/{id}/notify`로 관심 알림을 보냅니다.

`OPENAI_API_KEY`가 없으면 검색 시 파싱 실패 오류가 납니다. 그 외 기능은 영향이 없습니다.

## DB 마이그레이션

스키마는 [Flyway](https://flywaydb.org/)로만 변경합니다. `spring.jpa.hibernate.ddl-auto`는 `validate`로 고정돼 있어서, 엔티티와 스키마가 다르면 앱이 시작되지 않습니다.

마이그레이션 파일은 `src/main/resources/db/migration`에 있고 앱 시작 시 파일명 순서대로 자동 실행됩니다. `V1__init.sql`이 기준 스키마라서 빈 DB에서 앱을 띄우면 모든 팀원이 같은 스키마를 갖게 됩니다.

### 스키마를 바꾸는 방법

1. `V<다음 번호>__<설명>.sql` 파일을 새로 만듭니다. 번호는 순차적이어야 합니다.
2. **이미 병합(푸시)된 마이그레이션은 절대 수정하지 않습니다.** 수정하면 이미 적용된 DB에서 체크섬 불일치로 앱이 시작되지 않습니다. 항상 새 파일로 추가하세요.
3. 마이그레이션에 맞춰 JPA 엔티티를 수정합니다.
4. `./gradlew bootRun` 또는 `./gradlew test`로 마이그레이션 적용과 `validate` 통과를 확인합니다.
5. 마이그레이션과 엔티티 변경을 같은 커밋(PR)에 담습니다.

현재 최신 버전은 `V26`입니다. 주요 이력: `V11` 케이터링 카테고리 추가, `V15` 매칭 요청 테이블, `V16` 카테고리 개편(펜션/전세 버스/음식점/워크숍/파티룸), `V17` 매칭 요청의 카테고리 그룹, `V18` 호스트 관심 알림 타입, `V21` 요청글 완료 상태(`COMPLETED`)·리뷰/키워드 알림 타입·키워드 알림 테이블, `V22` 예약 환불, `V23` 결제 영수증 주소, `V24` 서비스·옵션 사진 여러 장, `V25` 옵션 기준 인원·편의시설, `V26` 알림 이동 대상.

## 환경변수

로컬 개발은 환경변수 없이 동작하고, 배포할 때는 아래 값을 설정합니다.

| 변수 | 설명 | 기본값 |
|---|---|---|
| `PORT` | HTTP 포트 (PaaS가 주입) | `8080` |
| `DB_URL` / `DB_USERNAME` / `DB_PASSWORD` | PostgreSQL 접속 정보 | `jdbc:postgresql://localhost:5432/mt_hub` / `postgres` / `1234` |
| `JWT_SECRET` | JWT 서명 키. **배포 시 반드시 새 값으로 설정** (기본값은 GitHub에 공개돼 있음) | 개발용 값 |
| `JWT_ACCESS_EXPIRATION_MS` | 액세스 토큰 유효 시간(ms) | `1800000` (30분) |
| `JWT_REFRESH_EXPIRATION_DAYS` | 리프레시 토큰 유효 기간(일) | `14` |
| `FRONTEND_ORIGINS` | 소셜 로그인 결과(토큰)를 받을 프론트 주소, 쉼표로 여러 개. **배포에서는 반드시 설정** (비우면 모든 주소로 보내 위험) | (없음) |
| `AUTH_RATE_LIMIT_ENABLED` | IP별 로그인/가입/토큰 갱신 호출 한도 사용 여부 | `true` |
| `AUTH_RATE_LIMIT_LOGIN_PER_MINUTE` / `_SIGNUP_PER_HOUR` / `_REFRESH_PER_MINUTE` | IP별 한도 (로그인 분당, 가입 시간당, 갱신 분당) | `30` / `60` / `60` |
| `AUTH_LOGIN_MAX_FAILURES` / `AUTH_LOGIN_LOCK_MINUTES` | 계정 하나의 로그인 실패 허용 횟수와 잠금 시간 | `5` / `10` |
| `FILE_STORAGE_TYPE` | 업로드 이미지 저장소: `local` 또는 `s3` | `local` |
| `FILE_UPLOAD_DIR` | `local`일 때 저장 경로 | `uploads/services` |
| `FILE_BASE_URL` | `local`일 때 클라이언트에 내려줄 URL 접두사 | `http://localhost:8080/files/services` |
| `FILE_S3_BUCKET` | `s3`일 때 버킷 이름 | (없음) |
| `FILE_S3_REGION` | `s3`일 때 리전 | `ap-northeast-2` |
| `FILE_S3_PUBLIC_BASE_URL` | CloudFront 등을 앞에 둘 때의 도메인. 비우면 S3 URL 사용 | (없음) |
| `OPENAI_API_KEY` | 추천 매칭용 OpenAI 키 | (없음) |
| `OPENAI_MODEL` | 사용할 모델 | `gpt-4o-mini` |
| `OAUTH_{KAKAO,NAVER,GOOGLE}_CLIENT_ID` / `_CLIENT_SECRET` | 소셜 로그인 키 | (없음) |
| `OAUTH_{KAKAO,NAVER,GOOGLE}_REDIRECT_URI` | `https://<백엔드 도메인>/api/oauth/{provider}/callback` | `http://localhost:8080/api/oauth/{provider}/callback` |

- OAuth 키가 없어도 앱은 뜨지만 해당 제공자의 소셜 로그인은 동작하지 않습니다.
- **OpenAI 키 (AI 픽, 추천 매칭)**: 로컬에서는 `backend/config/application.yaml`에 `openai.api-key`를 넣으면 됩니다(틀이 들어 있고, `config/` 폴더는 git에 올라가지 않습니다). 배포에서는 `OPENAI_API_KEY` 환경변수(시크릿)로 넣습니다. 키는 코드, 커밋, 채팅에 남기지 마세요.
  - 키가 없거나 호출이 실패하면 AI 픽은 요청서 입력값(날짜, 인원, 예산 등)만으로 추천하고, `/api/matching/search`는 오류를 돌려줍니다.
  - 비용 보호: 사용자 1명당 분당 호출 한도(`OPENAI_RATE_LIMIT_PER_MINUTE`, 기본 10회)를 넘으면 AI 픽은 GPT 없이 추천하고 `/api/matching/search`는 429를 돌려줍니다. 응답 길이와 대기 시간(연결 5초, 응답 20초)에도 상한이 있습니다.
  - 분석 결과 보정: 연도 없는 날짜가 이미 지났으면 다음 해로 옮기고, 원문에 유형을 가리키는 말(펜션, 버스, 식당 등)이 없는데 모델이 카테고리를 추측했으면 숙박 그룹 또는 필터 없음으로 낮춰서 더 넓게 찾습니다.
  - 실제 분석 품질 확인: `./gradlew test --tests "*OpenAiMatchParserLiveTest" --console=plain` (키가 없으면 건너뜁니다. 호출마다 소액의 토큰이 듭니다)
- 배포 도메인이 정해지면 카카오/네이버/구글 개발자 콘솔에도 redirect URI를 등록해야 합니다. 코드로는 할 수 없습니다.
- `s3` 저장소는 AWS SDK 기본 자격증명 체인을 사용합니다(App Runner에서는 인스턴스 역할). `local`은 컨테이너 재시작 시 파일이 사라지므로 장기 운영에는 `s3`를 쓰세요.


```bash
docker build -t mthub-backend .
docker run -p 8080:8080 --env-file .env mthub-backend
```

## 테스트 기록

- [프론트·백엔드 통합 테스트 결과 및 버그 수정 (2026-10-17)](docs/integration-test-report-2026-10-17.md)

## 알려진 제한

- 결제는 기본이 PG 없이 서버가 바로 승인하는 목업(`payment.provider=mock`)입니다. `payment.provider=toss`와 토스페이먼츠 테스트 키로 결제 승인과 환불 연동을 켤 수 있습니다 ([docs/toss-payments.md](docs/toss-payments.md)). 웹훅, 가상계좌는 지원하지 않습니다.
- 비밀번호 재설정, 회원 탈퇴, 1:1 문의, 채팅방 나가기/차단/알림 끄기 API는 아직 없습니다.
- 추천 매칭의 날짜 필터는 호스트가 직접 막는 휴무일을 반영하지 못하고, 예약 생성 시 중복 예약을 막는 로직도 아직 없습니다 (추천 결과에서만 걸러집니다).
- 헬스체크용 Actuator가 없어서 App Runner 헬스체크 경로는 `/`로 지정해야 합니다.
