# 백엔드 할 일 — 프론트엔드 개편분

이번 프론트 작업(AI 픽, 결제, 홈, 알림, 로그인)으로 백엔드에 새로 생긴 일을 한 장에 모았어요. 자세한 요청·응답 형식은 각 명세 문서에 있어요.

공통 규칙은 기존 API와 같아요.

- 응답 형식: `{ "success": true, "data": ..., "message": "..." }`
- 인증 헤더: `Authorization: Bearer <JWT>`
- `success: false`이면 프론트가 `message`를 사용자에게 그대로 보여줘요. 사용자가 읽을 수 있는 문장으로 써 주세요.

---

## 한눈에 보기

> **백엔드 구현 현황**: 1~5번과 7번은 구현됐어요(결제 prepare/confirm, 예약 응답 `postId`, AI 픽 매칭·알림, `AI_PICK_REQUEST`, 실시간 알림 큐, 시세 API). 6번(비밀번호 재설정)과 8번(FCM)은 아직이에요. 예약 응답의 `quoteId`는 원래 있었고 `postId`를 추가했어요.

| # | 할 일 | 종류 | 우선순위 | 명세 |
|---|---|---|---|---|
| 1 | 결제 준비·승인 API | 새 API 2개 | **필수** | `docs/payment_api.md` |
| 2 | 예약 응답에 `quoteId` 추가 | 기존 응답 수정 | **필수** | 이 문서 2번 |
| 3 | AI 픽 매칭·알림 API | 새 API 2개 | **필수** | `docs/ai_pick_api.md` |
| 4 | 알림 타입 `AI_PICK_REQUEST` | 기존 기능 확장 | **필수** | `docs/ai_pick_api.md` 3-1 |
| 5 | 실시간 알림 소켓 큐 | 기존 소켓 확장 | 권장 | `docs/ai_pick_api.md` 3-2 |
| 6 | 비밀번호 재설정 API | 새 API 1개 | 권장 | 이 문서 6번 |
| 7 | 시세 API | 새 API 1개 | 후속 | 이 문서 7번 |
| 8 | 잠금화면 푸시(FCM) | 새 기능 | 후속 | `docs/ai_pick_api.md` 4번 |
| 9 | 알림에 이동 대상 추가 | 기존 응답 수정 | ✅ 완료 (11/2) | 이 문서 9번 |
| 10 | 옵션 상세 정보 필드 | 기존 API 수정 | ✅ 완료 (11/2) | 이 문서 10번 |
| 11 | 사진 여러 장 (서비스·옵션) | 새 API + 응답 수정 | ✅ 완료 (11/2) | 이 문서 11번 |

> **최종발표 대비 추가 요청 (11/1)**: 9~11번이에요. **11/2 백엔드 완료** — 실제 형식은 `docs/frontend-handoff-2026-11.md`를 기준으로 해요(아래 9~11번은 처음 요청한 제안이에요). 10/27 develop에 올라온 **키워드 알림(`/api/keyword-alerts`), 리뷰 정렬(`?sort=`), 리뷰 알림(`REVIEW_RECEIVED`), 요청글 `COMPLETED` 상태**는 확인했고, 프론트에서 연결할게요.

이번에 **바뀌지 않은** 기존 API는 그대로 쓰고 있어요: 로그인·회원가입, 게시글·견적, 서비스, 찜, 채팅, 예약 생성·취소, 리뷰, 알림 목록.

---

## 헷갈리기 쉬운 부분 (백엔드 작업 필요 없음)

| 상황 | 실제로는 |
|---|---|
| 탐색 탭에 **서비스 검색**이 생겼다 → 검색 API가 필요한가? | **필요 없어요.** `GET /services` 전체 목록을 받아서 프론트가 서비스명·지역·호스트·특징으로 걸러내요. 서비스가 수백 개 이상으로 늘어나면 그때 서버 검색 API(`GET /services?query=`)를 함께 검토해요. |
| 서비스명이 **SPACE HUB**로 바뀌었다 → 백엔드도 바꿔야 하나? | **바꿀 필요 없어요.** 백엔드 패키지명(`mthub`), 소셜 로그인 메시지 이름(`mthub-oauth-*`)도 그대로 둬도 돼요. 결제 주문명(`orderName`)만 서버가 정해서 내려주면 돼요. |
| 홈·탐색·로그인·회원가입 화면이 크게 바뀌었다 | **화면만 바뀌었어요.** 이 위 표에 있는 항목 외에 API 변경은 없어요. |
| 화면 캡처나 데모에서 본 데이터(예: "강릉 바다펜션", "가평 숲속 독채")가 서버 데이터와 다르다 | 프론트의 **Mock 샘플 데이터**예요. 기본 빌드에서는 Mock이 꺼져 있어서 서버 데이터만 보여요. |

### 카테고리 이름 매핑 (주의)

화면의 카테고리 5개는 백엔드의 새 enum으로 이렇게 보내요. 백엔드 enum이 `PENSION`/`CHARTER_BUS`/`RESTAURANT`/`WORKSHOP`/`PARTY_ROOM`으로 바뀌었어요. 옛 값(`ACCOMMODATION` 등)을 보내면 서버가 400으로 거부하고, 메시지에 사용 가능한 값을 알려줘요.

| 화면 | 백엔드 enum |
|---|---|
| 펜션 | `PENSION` |
| 식당 | `RESTAURANT` |
| 전세버스 | `CHARTER_BUS` |
| 워크숍 | `WORKSHOP` |
| 파티룸 | `PARTY_ROOM` |

- 서버 응답(`GET /services`, `GET /posts` 등)의 `category`도 같은 새 값으로 내려와요.
- 화면 이름과 enum 이름의 뜻이 같아서 읽을 때 따로 해석할 필요가 없어요.
- enum을 새로 만들거나 바꾸면 프론트 `lib/services/api_service.dart`의 `_categoryToBackend`, `_catLabels`도 함께 바꿔야 해요.

---

## 1. 결제 준비·승인 · 필수

- `POST /api/payments/prepare`: 결제 주문을 만들고 금액을 확정해요. 금액은 서버가 예약 정보로 다시 계산해 주세요.
- `POST /api/payments/confirm`: PG 인증 결과로 최종 승인하고 예약을 확정해요.
- **기존 `PATCH /reservations/{id}/pay`는 프론트에서 더 이상 호출하지 않아요.** 이 두 API가 없으면 실제 서버에서 결제가 되지 않아요.
- PG를 붙이기 전에는 prepare 응답의 `pgProvider`를 `null`로 주면, PG 결제창 없이 바로 confirm을 호출해요(테스트 단계).

자세한 내용은 `docs/payment_api.md`를 봐 주세요.

## 2. 예약 응답에 `quoteId` 추가 · 필수 · 작업량 작음

**대상**: `GET /api/reservations/me`

홈의 "진행 중" 카드는 **요청 → 제안 도착 → 예약 → 결제** 진행 표시를 보여줘요. 예약이 어느 요청의 어느 제안에서 생겼는지 알아야 진행 표시를 "예약" 단계로 넘길 수 있어요.

```json
{
  "reservationId": 42,
  "quoteId": 7,
  "postId": 3,
  "optionName": "가평 숲속 독채 · 1박",
  "startDate": "2026-11-03",
  "endDate": "2026-11-04",
  "headcount": 35,
  "price": 1200000,
  "reservationStatus": "PENDING",
  "paymentStatus": "PENDING",
  "hostId": 12
}
```

- **추가할 필드**: `quoteId`는 제안 수락으로 생긴 예약일 때 넣어 주세요. `postId`는 권장이에요. 즉시 예약처럼 제안 없이 생긴 예약이면 둘 다 `null`이면 돼요.
- **나머지 필드**는 지금도 쓰고 있어요. 이름을 바꾸지 말아 주세요.
- `quoteId`가 없으면 생기는 문제: 요청 카드가 "제안 도착"에 멈춰 있고, 같은 예약이 별도 카드로 한 번 더 보여요.

## 3. AI 픽 매칭·알림 · 필수

- `POST /api/ai-pick/matches`: 사용자가 적은 문장과 정리된 조건으로 서비스를 추천해요.
- `POST /api/ai-pick/notifications`: 사용자가 고른 서비스의 호스트들에게 알림을 보내요.

자세한 내용은 `docs/ai_pick_api.md`를 봐 주세요.

## 4. 알림 타입 `AI_PICK_REQUEST` · 필수

- `GET /api/notifications` 응답에 새 `type`을 추가해 주세요. 3번 알림 전송 API가 호스트마다 이 타입으로 알림을 저장하면 돼요.
- 제목은 프론트가 `type`을 보고 정해요. 본문은 `message`를 그대로 보여줘요.

## 5. 실시간 알림 소켓 큐 · 권장

- 기존 STOMP `/ws-chat` 연결에서 개인 큐 **`/user/queue/notifications`**로 알림 JSON 1건을 보내 주세요.
- 프론트는 메시지가 오면 앱 상단에 알림 배너를 띄워요.
- 이 큐가 없어도 동작은 해요. 프론트가 30초마다 알림 목록을 다시 조회하기 때문에 최대 30초 늦게 뜰 뿐이에요.

## 6. 비밀번호 재설정 · 권장

**대상**: `POST /api/users/password-reset`

로그인 화면의 "비밀번호를 잊었어요" 화면은 완성됐지만, **API가 없어서 지금은 화면만 동작해요.** 실제로 메일이 가지 않아요.

```json
// 요청
{ "email": "user@example.com" }

// 응답 data
null
```

- 가입하지 않은 이메일이어도 **항상 성공으로 응답해 주세요.** 가입 여부가 드러나지 않게 하기 위해서예요.
- API가 생기면 프론트에서 연결 한 줄만 추가하면 돼요(`login_screen.dart`의 🔄 표시 위치).

## 7. 시세 API · 후속

아래 화면의 시세 숫자는 아직 **프론트에 넣어 둔 샘플 데이터**(`lib/models/reverse_data.dart`의 `kListings`)예요.

- 카테고리 화면의 시세 막대와 시세 목록
- 요청서 아래쪽의 "청주 평균 시세" 안내

실제 숫자를 쓰려면 아래 같은 API가 필요해요. 필드는 협의해서 정하면 돼요.

```
GET /api/stats/prices?category=PENSION
→ { "min": 190000, "avg": 413000, "max": 690000, "unitLabel": "1박 · 단체 기준", "count": 6 }
```

## 8. 잠금화면 푸시(FCM) · 후속

앱이 꺼져 있을 때 호스트 잠금화면에 알림을 띄우려면 FCM이 필요해요. 토큰 등록 API와 발송 방법은 `docs/ai_pick_api.md` 4번에 있어요.

## 9. 알림에 이동 대상 추가 · 필수

**대상**: `GET /api/notifications`, 소켓 `/user/queue/notifications`

알림을 누르면 관련 화면으로 이동하게 바꿔요. 지금 응답(`notificationId`, `type`, `message`, `isRead`, `createdAt`)에는 무엇에 대한 알림인지가 없어서 이동할 수 없어요.

```json
{
  "notificationId": 31,
  "type": "QUOTE_RECEIVED",
  "message": "새 견적이 도착했어요",
  "isRead": false,
  "createdAt": "2026-11-03T14:20:00",
  "targetType": "POST",
  "targetId": 3
}
```

- **추가할 필드**: `targetType`, `targetId`. 이동할 곳이 없는 알림은 둘 다 `null`이면 돼요.
- 알림을 저장할 때 대상도 함께 저장해야 해서 `Notification` 엔티티에 컬럼이 필요해요. 기존 알림은 `null`로 두면 돼요.

| 알림 `type` | `targetType` | `targetId` | 이동하는 화면 |
|---|---|---|---|
| `QUOTE_RECEIVED`, `QUOTE_ACCEPTED`, `QUOTE_REJECTED` | `POST` | postId | 요청글 상세 |
| `RESERVATION_CONFIRMED`, `RESERVATION_CANCELLED` | `RESERVATION` | reservationId | 마이 › 예약 내역 |
| `MESSAGE_RECEIVED` | `CHAT_ROOM` | chatRoomId | 채팅방 |
| `KEYWORD_POST_MATCHED` | `POST` | postId | 요청글 상세 |
| `REVIEW_RECEIVED` | `SERVICE` | serviceId | 서비스 상세 (리뷰) |
| `AI_PICK_REQUEST`, `HOST_INTEREST_RECEIVED` | ? | ? | 이동할 화면이 있으면 알려 주세요. 없으면 `null` |

## 10. 옵션 상세 정보 필드 · 필수

**대상**: `POST /services/{id}/options`, 서비스 조회 응답의 `options[]`

옵션(방, 버스 크기 등)마다 상세 페이지를 만들어요. 예를 들어 펜션은 방마다 인원과 편의시설이 달라서, 예약하기 전에 옵션별로 확인할 수 있어야 해요.

```json
{
  "optionId": 7,
  "name": "큰방 (복층)",
  "description": "거실 + 침실 2개, 바비큐 테라스",
  "price": 250000,
  "capacity": 20,
  "baseCapacity": 12,
  "amenities": ["바비큐", "주차", "와이파이", "취사 가능"],
  "imageUrl": "https://..."
}
```

- **추가할 필드**:
  - `baseCapacity`(기준 인원, 숫자): 없으면 `null`.
  - `amenities`(편의시설, 문자열 배열): 없으면 `[]`. 호스트가 자유롭게 입력해요.
- 기존 `capacity`는 지금처럼 **최대 인원**이에요.
- 옵션을 고칠 수 있는 API(`PATCH /services/{id}/options/{optionId}`)가 있으면 좋아요. 지금은 삭제 후 다시 등록해야 해요.

## 11. 사진 여러 장 (서비스·옵션) · 확인 요청

develop에는 아직 사진 1장 업로드(`POST /services/{id}/image`, `.../options/{optionId}/image`, 파트 이름 `file`)와 응답의 `imageUrl` 1개만 있어요.

- **작업 중이거나 push 전이면** 업로드·삭제 주소와 응답 필드 이름만 알려 주세요. 그대로 맞출게요.
- **아직 시작 전이면** 아래 형식을 제안해요.

```
POST   /api/services/{serviceId}/images                       (multipart, 파트 이름 images, 여러 개)
POST   /api/services/{serviceId}/options/{optionId}/images
DELETE /api/services/{serviceId}/images/{imageId}
DELETE /api/services/{serviceId}/options/{optionId}/images/{imageId}
```

조회 응답에는 서비스와 각 옵션에 `images: [{ "imageId": 11, "url": "..." }]`를 올린 순서대로 넣어 주세요. 기존 `imageUrl`은 첫 번째(대표) 사진으로 남겨 주세요. 목록 카드에서 계속 써요.

---

## 소셜 로그인 팝업 메시지 이름 (약속)

소셜 로그인 팝업은 `OAuthController`가 `postMessage`로 보내는 메시지 `type`으로 결과를 받아요.

- 프론트가 받는 이름: `mthub-oauth-success` / `mthub-oauth-error` (**지금 백엔드가 보내는 이름 그대로**)
- 브랜드를 SPACE HUB로 바꾸면서 `spacehub-oauth-success` / `spacehub-oauth-error`도 함께 받게 해 뒀어요. 백엔드가 이름을 바꿔도, 그대로 둬도 동작해요.
- 이 밖의 이름으로 바꾸려면 프론트 `lib/services/oauth/oauth_popup_web.dart`의 `_oauthPrefixes`도 같이 바꿔야 해요.

## 이미 받고 있지만 꼭 유지해야 하는 응답 필드

| API | 필드 | 쓰는 곳 |
|---|---|---|
| `GET /posts` | `userId` | 홈·탐색에서 "내 요청" 판단. 없으면 이름으로 비교해요 |
| `GET /reservations/me` | `paymentStatus` (`PENDING`/`PAID`) | 결제 버튼, 결제완료 표시, 홈 진행 표시 |
| `GET /services` | `options[].capacity`, `options[].price` | 홈 "내 요청에 맞는 곳"의 인원 수용·예산 판단 |

## 목록 응답에 개수 추가 요청 (성능)

`GET /posts`는 글마다 `/quotes`, `GET /services`는 서비스마다 `/reviews/service`를 따로 불러요. 글·서비스가 N개면 요청이 N+1번 나가요. `PostResponse`에 제안 수, `ServiceResponse`에 리뷰 수·서비스별 평균 평점이 있으면 목록은 요청 한 번으로 끝낼 수 있어요.

## 앱 소셜 로그인 방식 결정 필요

웹은 팝업으로 동작하지만, 앱은 같은 방식을 쓸 수 없어요. 구글이 앱 내 WebView 로그인을 차단하고, 콜백 페이지의 `window.opener`도 앱에는 없어요. 앱 시연에 소셜 로그인이 필요하면 아래 방식을 제안해요.

1. 앱이 외부 브라우저로 `/oauth/{provider}/authorize?client=app`을 연다
2. 서버 콜백이 로그인을 마치고 `spacehub://oauth?code=일회용코드`로 이동시킨다 (토큰을 주소에 직접 넣지 않기 위해 일회용 코드 사용)
3. 앱이 주소를 받아 새 API로 코드를 토큰으로 바꾼다

서버에서 필요한 일은 `client=app` 분기와 코드 교환 API예요. 카카오·네이버·구글 콘솔의 Redirect URI는 지금 값을 그대로 써요. 프론트는 API가 정해지면 앱 주소 수신을 붙일게요. 시연에 필요 없다면 앱에서는 이메일 로그인만 두어도 돼요.

## 앱 결제는 배포된 결제 페이지를 사용

앱의 토스 결제는 배포된 `toss_pay.html`을 WebView로 열어요(`WEB_BASE_URL`, 기본값 `https://mthubtest.vercel.app`). 이 파일을 고친 커밋이 Vercel에 배포돼야 앱 결제가 동작해요. 배포 주소가 바뀌면 앱 빌드 때 `--dart-define=WEB_BASE_URL=주소`로 지정해주세요.

## 배포 전 같이 확인할 설정 (11/8)

| 항목 | 확인할 것 | 안 되면 생기는 일 |
|---|---|---|
| `FRONTEND_ORIGINS` | 프론트 주소(`https://mthubtest.vercel.app`, 로컬 개발이면 그 주소)가 들어 있는지 | 소셜 로그인 결과가 프론트로 전달되지 않아 로그인 창만 닫히고 아무 일도 안 일어나요. CORS도 같은 목록을 쓰면 API 호출 전체가 막혀요 |
| `spring.jackson.naming-strategy` | `application.yaml`의 이 키는 스프링 표준 이름이 아니라 지금은 무시되고 있어요. 고치더라도 스네이크 케이스로 바꾸면 안 돼요 | 응답 이름이 `user_id`처럼 바뀌어 앱이 응답을 하나도 못 읽어요 |
| Vercel 배포 | develop 최신 프론트가 배포됐는지 (`toss_pay.html` 포함) | 앱 결제가 옛 결제 페이지를 열어 결과를 받지 못해요 |
| `PAYMENT_PROVIDER` | 토스 테스트 결제면 `toss`, 결제 없이 시연하면 `mock` | 결제창이 안 열리거나 실제 승인 단계가 빠져요 |
| GitHub Actions | 무료 사용량이 거의 다 차서 배포·이미지 빌드가 멈출 수 있어요 | 서버·웹이 최신 코드가 아니에요 |

프론트 빌드 설정은 `frontend/config/prod.json`에 모아 두었어요. 배포 워크플로도 `--dart-define-from-file=config/prod.json`을 쓰면 주소를 한곳에서 관리할 수 있어요(선택).

## 앱 푸시 알림 결정 필요

지금 알림은 앱이 켜져 있을 때만 와요(소켓 + 30초 확인). 앱을 닫아도 알림을 받으려면 FCM이 필요하고, Firebase 프로젝트 생성, 서버의 토큰 저장·발송 API, 앱 설정 파일(`google-services.json`)이 있어야 해요. 전시회 시연에 꼭 필요한지부터 정하면 좋겠어요.

## 회원 탈퇴 API 없음

서버에 탈퇴 API(`DELETE /users/me` 등)가 없어요. 앱의 탈퇴 버튼이 서버 호출 없이 로그인 정보만 지우고 있어서 버튼을 뺐어요. 넣기로 하면 API 추가 후 화면을 다시 연결해요.

## 역매칭 알림의 빈 고리 (11/8 · 권장)

"조건만 올리면 사장님들이 먼저 제안"이 서비스의 핵심인데, 지금은 두 군데에서 연결이 끊겨 있어요.

**1. 새 요청이 맞는 사장님에게 알려지지 않아요.** 요청글이 올라가면 키워드를 등록한 사장님에게만 알림이 가요(`KeywordAlertService`). 키워드를 안 쓰는 사장님은 요청 보드를 직접 열어야 알 수 있어서, 손님은 제안 없이 기다리기 쉬워요.

- 제안: 요청글이 등록되면 **같은 카테고리 서비스를 가진 사장님**에게 알림을 보내요(본인 제외, 키워드 알림과 겹치면 한 번만). 타입은 새로 만들거나 `KEYWORD_POST_MATCHED`를 재사용하고, 이동 대상은 `POST` + 글 ID로 해 주세요. 그러면 프론트는 바꿀 것 없이 누르면 요청 상세로 가요.

**2. AI 픽 알림을 받은 사장님이 할 수 있는 게 없어요.** `AiPickService.notifyHosts`가 이동 대상 없이 알림을 보내서, "게스트와 매칭을 시작해보세요"를 눌러도 어떤 손님인지, 어디로 연락해야 할지 알 수 없어요.

- 제안: 손님이 요청글을 함께 올린 경우 `POST` + 글 ID를 대상으로 붙여 주세요. 요청글이 없으면 손님과의 채팅방을 만들어 `CHAT_ROOM`을 대상으로 붙이는 방법도 있어요.
- 프론트 임시 처리(11/8): 대상이 없는 AI 픽·관심 알림을 누르면 요청 보드의 "내 서비스에 맞는 요청"으로 보내요(`NotifItem.canOpen`). 서버가 대상을 붙이면 그쪽으로 바로 가요.

**3. 바로 예약을 사장님이 확정·거절해도 손님은 몰라요.** `ReservationService.confirmReservation`은 알림을 보내지 않아요(거절은 취소 알림이 가요). 손님은 예약 내역을 직접 열어 봐야 확정됐는지 알 수 있어요.

- 제안: 확정할 때 손님에게 `RESERVATION_CONFIRMED` + `RESERVATION` 대상으로 알림을 보내 주세요. 프론트는 이미 준비돼 있어요: 알림 제목 "예약이 확정됐어요!", 누르면 그 예약이 내 예약이면 예약 내역, 아니면 받은 예약으로 가요(11/8 수정).

## 자기 거래 막기 (11/8 · 권장)

서버가 아래 두 경우를 막지 않아요. 프론트는 화면에서 버튼을 숨겨 두었지만(내 요청에는 견적 버튼 없음, 내 서비스는 사장님 보기로 열림), API를 직접 부르면 만들어져요.

- 사장님이 **자기 서비스를 예약** (`ReservationService` 예약 생성): 서비스 주인과 예약자가 같으면 거절
- 손님이 **자기 요청글에 견적** (`QuoteService.createQuote`): 글 작성자와 견적 사장님이 같으면 거절

## 마감된 요청의 남은 견적 (11/8 · 선택)

손님이 한 제안을 수락하거나(`QuoteService.acceptQuote` → `post.close()`) 요청을 마감해도, 나머지 사장님들의 견적은 `PENDING`으로 남고 알림도 없어요.

- 프론트는 글이 마감됐으면 사장님의 "내가 보낸 견적"에 "다른 제안 선택됨" 또는 "요청 마감"으로 보이게 해 두었어요(qa_backlog Q151). 하지만 사장님은 앱을 열어 보기 전에는 알 수 없어요.
- 권장: 수락·마감 때 남은 PENDING 견적을 정리(예: `CLOSED` 상태 추가 또는 REJECTED)하고, 그 사장님들에게 "다른 제안이 선택됐어요" 알림을 보내기. 상태를 새로 만들면 프론트 `_kStatusLabel`에 한 줄 추가가 필요해요.

## 연동 테스트 방법

```powershell
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8080/api --dart-define=WS_BASE_URL=ws://localhost:8080/ws-chat
```

Mock 모드는 기본으로 꺼져 있어서 옵션 없이 실행하면 실제 서버를 호출해요. 연결할 때 확인할 항목은 `BACKEND_CONNECTION_CHECKLIST.md`에 있어요.

## 11/14 팀 테스트·통합테스트 후속 (프론트 Claude)

- **I-03 이용 전 리뷰 (서버)**: `ReviewService.createReview`가 CONFIRMED만 확인 → 결제(PAID)했고 이용 마지막 날(`endDate`, 없으면 `startDate`)이 오늘 이전·당일인 예약만 받도록. 앱은 Q267로 이미 막았지만 API 직접 호출은 열려 있다. 통합 테스트(`ReviewByService`, `ReviewPostKeyword`, `NotificationTarget`)가 미래 날짜 예약에 리뷰를 쓰므로 날짜를 과거로 바꿔야 함. 시연 데이터 도구(`frontend/test/tools/seed_demo_data_test.dart`)도 60일 뒤 예약에 리뷰를 넣으니 함께 과거 날짜로.
- **로컬 커밋 대기(백엔드)**: I-01/I-02/I-11 수정 + `V27__add_reservation_total_price.sql`. 이 PC에는 DB가 없어 통합 테스트는 못 돌렸고, 컴파일·단위 테스트(`ReservationPriceTest`, `PriceEstimatorTest`, `RefundPolicyTest`)만 통과. 배포 전 `./gradlew test`(DB 있는 곳) 부탁.
- **이름·전화번호 서버 검증**: `UserUpdateRequest`에 규칙이 없다 — 앱 규칙(완성 한글·영문 2~20자, 휴대폰 01X 10~11자리)과 같게 `@Pattern` 추가 권장.
- **배포 순서 주의 (I-02)**: 서버가 총액을 받기 시작하면, 예전 웹·예전 APK는 바로 예약 결제 화면에 옵션 1회 가격을 띄웠다가 결제 준비에서 "결제 금액이 변경됐어요"로 멈춘다(2박 이상 펜션, 2명 이상 식당, 2일 이상 파티룸·워크숍·버스). 1박 펜션은 금액이 같아 영향 없음. → 백엔드 배포와 **같은 때** 웹 재배포(Vercel은 김민석 님 커밋으로만 배포됨, 11/14 확인: 배포본에 11/11 커밋 "회비 안내"가 없음)와 새 APK가 필요.

## 요청 보여 주기 — 손님이 맞는 사장님께 "내 요청 봐 주세요" (11/14 · 전시 핵심)

손님이 요청을 올린 뒤(등록 축하 창 "맞는 사장님께 바로 보내기", 요청 상세 아래 "맞는 사장님께 내 요청 보내기") 같은 카테고리 서비스 최대 5곳을 골라 알림을 보낸다. 새 API 없이 **기존 `POST /ai-pick/notifications`를 그대로** 쓰고, 본문에 `postId`(숫자)를 더 보낸다. 지금 서버는 모르는 필드라 무시하고, 알림은 대상 없이 가서 사장님이 누르면 앱이 "내 서비스에 맞는 요청" 보드로 보낸다(동작은 함).

```json
{ "postId": 123, "query": "20명 펜션 찾아요", "category": "PENSION",
  "conditions": { "postId": "123", "title": "...", "region": "...", "headcount": 20, "budget": 1000000, "schedule": "..." },
  "serviceIds": [11, 12, 13] }
```

서버에서 바꿀 것 (작음, `AiPickNotifyRequest` + `AiPickService.notifyHosts`):
1. `AiPickNotifyRequest`에 `Long postId`(선택) 추가.
2. `postId`가 있으면: 글이 있고 **작성자 = 요청한 손님**이고 모집 중인지 확인(아니면 403/400). 알림은 `notificationService.send(host, AI_PICK_REQUEST, message, NotificationTarget.POST, postId)` — 대상이 붙으면 앱은 고칠 것 없이 누르는 즉시 그 요청 상세(견적 보내기 버튼)로 간다.
3. 문구: `"'" + post.getTitle() + "' 요청을 보고 제안해 달라고 손님이 보냈어요"` 정도(지금 "AI 픽 요청이 도착했어요. … 게스트와 매칭을 시작해보세요"는 어디로 가야 할지 모름).
4. 남용 막기(권장): 같은 글·같은 사장님에게는 한 번만(이미 보낸 사장님은 건너뛰고 `sentCount`에서 뺌), 이미 이 글에 견적을 낸 사장님 제외. 앱도 한 번에 5곳, 같은 곳 두 번은 막지만 API 직접 호출은 열려 있다.

`postId`가 없으면(AI 픽 화면) 지금과 같게 동작하면 된다.

## 운영 읽기 11/15 새벽 (Q329) — 서버·데이터

1. **운영 요청 목록에 e2e 글 13건 + 서비스 "e2e 펜션" 4건**(`GET /posts`: "e2e 요청 … 수정", "e2e 거절 요청", "e2e 알림 문구", "e2e 요청 … `<script>alert(1)</script>` 🎉" 등). 전시 빌드는 앱에서 숨기지만(Q329) 웹·일반 빌드에는 그대로 보임 → 전시 전 `frontend/test/cleanup_e2e.sql` 실행(11/18 연휘). 같은 목록에 시드 "20명 펜션 찾아요"가 4건 겹침 — 정리할 때 같이 보면 좋음.
2. **바로 예약(확정 대기)이 사장님 알림에 안 옴**: demo-host-2 알림은 리뷰 2건뿐, 확정 대기 예약 139(이수아 → 속리산 숲속 풀빌라)는 알림이 없다. 예약이 생기면 사장님에게 `RESERVATION_REQUESTED` 같은 알림이 있으면 "예약 들어왔어요 → 확정" 장면이 자연스럽다(앱은 받은 예약 탭에서는 보임).
3. **요청 보드 맨 아래 팀 수동 테스트 글**: 작성자 이름 "조한서;ㅣㅏㅣ"(자판 흔적)로 "20명 펜션 찾아요" 모집 중 5건(postId 2·3·4·39·40), 10월 테스트 글 완료 3건(1 김민석·5 "테스트"·7 홍길동). e2e가 아니라 앱이 거르지 않음(실제 사용자 글과 구분 불가) → 전시 전 팀에서 마감 또는 삭제 판단(최소한 39·40 중복과 "테스트" 이름 정리). 사장님 요청 보드·맞는 요청에 관람객 눈에 보인다.
4. **팀원 테스트 리뷰**: 우마미 충북대점(서비스 7) 리뷰 2건이 "조한서;ㅣㅏㅣ"의 "으미미"·"최대 40인"(별 5). 탐색·서비스 상세에서 관람객에게 보임 → 위 3과 같이 팀 정리 판단.
5. (작음) `GET /users/me/notification-setting`이 500 "서버 오류" — 이 경로는 PATCH만 있어서 생기는 것(앱은 GET 안 씀). 405로 돌려주면 로그가 깨끗해짐.
6. **cleanup_e2e.sql 안전 확인(11/15 05시, 운영 읽기)**: 지울 대상 사장님(제목 "e2e " 서비스 14개의 주인 10명)과 요청 작성자(e2e 요청 11명)에게 **e2e가 아닌 서비스·요청은 0건** → 진짜 데이터가 같이 지워질 걱정 없음. 시연 계정(demo-*)은 SQL이 스스로 막음.

## 11/16 공학 점검에서 나온 서버 몫 (프론트 Claude · 전시 뒤 권장)

앱 쪽은 모두 지금 서버로 동작하게 맞춰 두었다. 아래는 사용자가 늘면 느려지거나 남용될 수 있는 곳이다. 전시(11/24)에는 데이터가 적어 문제 되지 않는다.

1. **목록 N+1 (성능)**: 위 "목록 응답에 개수 추가 요청"을 넓힌 것. 지금 앱은
   - 요청 목록: 글마다 `GET /quotes?postId=` (견적 수·최저가 표시용)
   - 서비스 목록: 서비스마다 `GET /reviews/service/{id}` (평점·리뷰 수)
   - 채팅 목록: 방마다 글 + 견적 + 메시지 → 방 20개면 GET 61번

   → `PostResponse`에 `quoteCount`·`minQuotePrice`, `ServiceResponse`에 `reviewCount`·`avgRating`, 채팅방 목록에 `lastMessage`·`lastMessageAt`(+ 아래 3의 `unreadCount`)를 넣어 주면 앱은 그 필드가 있을 때 개별 호출을 건너뛰게 바꾼다(필드 이름만 알려 주면 됨).
2. **AI 픽 알림 반복 제한**: `POST /ai-pick/notifications`에 중복 막기가 없다. 앱은 한 번에 5곳·같은 곳 두 번 안 보내지만, 화면을 다시 열거나 API를 직접 부르면 같은 사장님께 계속 간다. → 같은 손님·같은 서비스(또는 같은 `postId`·같은 사장님)는 하루 1번 등 서버에서 막고, 건너뛴 곳은 `sentCount`에서 빼기. ("요청 보여 주기" 4번과 같은 내용)
3. **채팅 안 읽음 수 서버 저장**: 지금 안 읽음 수는 앱이 켜져 있는 동안 소켓으로 받은 메시지만 센다(앱을 다시 켜면 0). → 방마다 `lastReadMessageId`(또는 읽은 시각)를 서버에 저장하고 `PATCH /chatrooms/{id}/read`, 목록에 `unreadCount`. 그러면 다른 기기·재시작 뒤에도 배지가 맞는다.
4. **요청 등록 중복 방지 키**: 앱은 등록 버튼 연타를 막지만(Q340), 응답이 늦거나 끊긴 뒤 다시 누르면 같은 글이 두 번 생길 수 있다(운영에 "20명 펜션 찾아요" 중복 5건). → `POST /posts`에 `Idempotency-Key` 헤더(앱이 폼 열 때 UUID 하나 만들어 보냄)를 받아, 같은 키는 처음 만든 글을 돌려주기. 견적 제출·예약 생성도 같은 방식이면 좋다.
