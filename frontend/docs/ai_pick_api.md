# AI 픽 — 백엔드 연동 명세

프론트 화면 흐름:

1. **조건 입력**: 사용자가 원하는 조건을 문장으로 적어요.
2. **AI 매칭**: 추천 서비스 목록을 보고 알림 보낼 곳을 골라요.
3. **전송 완료**: "견적 게시글도 등록할까요?"를 누르면 기존 `POST /posts` 흐름으로 이어져요.
4. **호스트 알림**: 호스트 앱 상단에 알림 배너가 떠요.

프론트 코드 위치:

| 내용 | 파일 |
|---|---|
| API 호출 | `lib/services/api_service.dart` → `fetchAiMatches`, `sendAiPickNotifications`, `notifFromServer` |
| 실시간 수신 | `lib/services/notification_service.dart` |
| 화면 | `lib/screens/ai_pick_page.dart`, `lib/widgets/notif_banner.dart` |

공통 규칙은 기존 API와 같아요.

- 응답 형식: `{ "success": true, "data": ..., "message": "..." }`
- 인증 헤더: `Authorization: Bearer <JWT>`
- 날짜 형식: `yyyy-MM-dd`

Mock 모드(`--dart-define=MOCK_MODE=true`)로 실행하면 아래 API를 호출하지 않고 프론트에서 가짜 데이터로 동작해요.

---

## 1. 매칭 조회: `POST /api/ai-pick/matches`

게스트가 적은 문장과 프론트가 정리한 조건을 보내면, 조건에 맞는 서비스 목록을 점수가 높은 순서로 돌려줘요.

**요청**

```json
{
  "query": "10월 15일~16일 1박, 대전 근처, 20명, 1인당 3~5만원, 바베큐장 있었으면",
  "category": "PENSION",
  "conditions": {
    "date": "2026-10-15",
    "nights": "1박",
    "people": 20,
    "budget": 100,
    "bbq": true,
    "amenities": ["노래방", "주차 넉넉"]
  }
}
```

| 필드 | 필수 | 설명 |
|---|---|---|
| `query` | O | 사용자가 적은 원문(최대 300자). 실제 AI 매칭에 쓰면 돼요. |
| `category` | X | enum(`PENSION`/`CHARTER_BUS`/`RESTAURANT`/`WORKSHOP`/`PARTY_ROOM`) 중 하나. 다른 값은 400이에요. 프론트가 카테고리를 못 읽으면 필드 자체가 빠져요. |
| `conditions` | O | 프론트 규칙 파서가 정리한 값. 키는 요청서(`NeedsFormPage`)의 항목 key와 같아요. 비어 있을 수 있어요. 참고용으로만 쓰세요. |

**응답 `data`**: 배열, 최대 12개를 권장해요.

```json
[
  {
    "serviceId": 12,
    "category": "PENSION",
    "title": "청평 힐사이드펜션",
    "region": "경기 가평",
    "minPrice": 40000,
    "priceUnit": "1인",
    "averageRating": 4.8,
    "reviewCount": 32,
    "score": 0.92,
    "matchPercent": 80,
    "matchedKeywords": ["펜션", "가평", "20명 수용", "바비큐"],
    "missedKeywords": ["노래방"]
  }
]
```

- 조건 일치 표시용 필드 (카드에 "조건 80% 일치"와 키워드 칩으로 보여줘요)
  - `matchPercent`: 사용자가 말한 조건(유형, 지역, 일정, 인원, 예산, 시설 키워드) 중 이 서비스가 만족하는 비율(0~100). 말한 조건이 하나도 없으면 `null`이라 표시하지 않아요.
  - `matchedKeywords`: 만족하는 조건. 예: `["펜션", "가평", "20명 수용", "예산 이내", "바비큐"]`
  - `missedKeywords`: 만족하지 못하는 조건. 예: `["노래방", "예산 초과"]`
  - 지역을 말했으면 그 지역의 서비스만, 날짜를 말했으면 그 날짜에 이용 가능한 서비스만 내려와요("가평"이면 청주 서비스는 없음). 둘 중 하나라도 만족하지 못하면 "근처" 같은 표현이 있어도 제외해서, `missedKeywords`에는 지역과 날짜가 들어가지 않아요.
- 프론트는 카드에 `청평 힐사이드펜션 / 경기 가평 · 1인 4만원~ · ★4.8(32)` 형태로 보여줘요.
- `priceUnit`은 생략할 수 있어요. 예: `"1인"`, `"1박"`, `"1대"`
- `minPrice`가 0이거나 없으면 가격 자리에 "가격 문의"로 보여줘요.
- 결과가 없으면 빈 배열(`[]`)을 주세요. 프론트가 "조건에 맞는 곳을 못 찾았어요" 화면을 보여줘요.
- 처음 3개는 기본으로 선택된 상태로 보여줘요.

---

## 2. 알림 전송: `POST /api/ai-pick/notifications`

게스트가 고른 서비스의 호스트들에게 알림을 보내요.

**요청**

```json
{
  "query": "10월 15일~16일 1박, 대전 근처 ...",
  "category": "PENSION",
  "conditions": { "people": 20, "date": "2026-10-15" },
  "serviceIds": [12, 31, 47]
}
```

**응답 `data`**

```json
{ "sentCount": 3 }
```

- `sentCount`는 실제로 알림을 보낸 호스트 수예요. 완료 화면에 "3곳의 호스트에게 알림을 보냈어요!"로 표시돼요.
- 한 호스트가 여러 서비스를 가지고 있으면 알림은 한 번만 보내 주세요.
- 백엔드에서 할 일:
  1. `serviceIds`를 기준으로 호스트를 찾아요.
  2. 호스트마다 알림을 1건씩 저장해요. 알림 `type`은 `AI_PICK_REQUEST`예요.
  3. 3번 항목의 실시간 전송을 해요.
- 실패하면 `success: false`와 `message`를 주세요. 프론트가 `message`를 그대로 스낵바에 띄워요.

---

## 3. 호스트 쪽 알림 수신

### 3-1. 알림 목록: 기존 `GET /api/notifications`, 그대로 사용

새 타입만 추가하면 돼요.

```json
{
  "notificationId": 101,
  "type": "AI_PICK_REQUEST",
  "message": "지금 확인하고 게스트와 매칭을 시작해보세요",
  "createdAt": "2026-10-17T09:41:00",
  "isRead": false
}
```

알림 제목은 프론트가 `type`을 보고 정해요. `AI_PICK_REQUEST`이면 "게스트가 {호스트 이름}님을 기다려요!"로 보여줘요. 본문은 `message`를 그대로 보여줘요.

### 3-2. 실시간 전송: 기존 STOMP `/ws-chat` 연결 재사용 (권장)

- 구독 주소: `/user/queue/notifications`
- 보낼 내용(payload): 3-1의 알림 JSON 1건 그대로

```java
messagingTemplate.convertAndSendToUser(hostUserId, "/queue/notifications", notificationDto);
```

- 프론트는 앱이 켜져 있는 동안 이 큐를 구독하고, 메시지가 오면 상단 배너를 띄워요.
- 소켓을 아직 못 붙였으면 프론트가 30초마다 `GET /notifications`를 조회해서 새 알림을 확인해요. 그래서 1~3-1만 먼저 만들어도 동작해요.

---

## 4. (나중에) 잠금화면 푸시: FCM

앱이 꺼져 있을 때 잠금화면에 알림을 띄우려면 FCM이 필요해요. 1~3과는 따로 진행할 수 있어요.

| 담당 | 할 일 |
|---|---|
| 프론트 | `firebase_messaging`을 추가하고, 로그인 후 디바이스 토큰을 등록해요. |
| 백엔드 | 토큰을 저장하고, 2번에서 알림을 저장할 때 FCM도 함께 발송해요. |

FCM 발송 형식: `notification.title`은 3-1의 제목 규칙을 따르고, `notification.body`는 `message`를 넣어요.

토큰 등록 API는 이렇게 제안해요.

`POST /api/users/me/push-tokens`

```json
{ "token": "...", "platform": "web | android | ios" }
```

이 기능이 필요하면 Firebase 프로젝트 설정값을 프론트에 공유해 주세요.
