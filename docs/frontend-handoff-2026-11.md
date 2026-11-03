# 프론트 연동 변경 사항 (2026-11)

`frontend/docs/backend_todo.md`의 9~11번 요청에 대한 답과, 10/27 이후 백엔드에 추가된 API를 한곳에 정리했습니다. 응답 형식은 기존과 같습니다(`{ "success": ..., "data": ..., "message": ... }`).

## 한눈에 보기

| 요청 | 상태 | 비고 |
|---|---|---|
| 9. 알림에 이동 대상 추가 | 완료 | `targetType`, `targetId` |
| 10. 옵션 상세 필드 | 완료 | `baseCapacity`, `amenities`, 옵션 수정(`PATCH`) |
| 11. 사진 여러 장 | 완료 | 파트 이름은 `images`(`files`도 받음) |
| 옵션 상세 페이지용 API | 완료 | `GET /api/services/{serviceId}/options/{optionId}` |
| 예약 취소와 환불 | 완료 | 결제한 예약도 취소 가능, 환불 금액 미리보기 |
| 토스페이먼츠 결제 | 완료(테스트 키) | prepare 응답 필드 추가, confirm에 `paymentKey` 필수 |

배포되면 운영 서버에 반영됩니다. DB 마이그레이션(V22~V26)은 서버가 뜰 때 자동으로 적용됩니다.

---

## 9. 알림 이동 대상

`GET /api/notifications`와 소켓 `/user/queue/notifications`의 알림 객체에 두 필드가 추가됐습니다. 이동할 곳이 없으면 둘 다 `null`입니다.

```json
{
  "notificationId": 31,
  "type": "QUOTE_RECEIVED",
  "message": "...",
  "isRead": false,
  "createdAt": "2026-11-03T14:20:00",
  "targetType": "POST",
  "targetId": 3
}
```

| 알림 `type` | `targetType` | `targetId` | 받는 사람 |
|---|---|---|---|
| `QUOTE_RECEIVED` | `POST` | postId | 글쓴이 |
| `QUOTE_ACCEPTED`, `QUOTE_REJECTED` | `POST` | postId | 견적을 낸 호스트 |
| `KEYWORD_POST_MATCHED` | `POST` | postId | 키워드를 등록한 사용자 |
| `RESERVATION_CONFIRMED` | `RESERVATION` | reservationId | 호스트(게스트가 결제 완료) |
| `RESERVATION_CANCELLED` | `RESERVATION` | reservationId | 취소하지 않은 쪽 |
| `MESSAGE_RECEIVED` | `CHAT_ROOM` | chatroomId | 메시지를 받은 사람 |
| `REVIEW_RECEIVED` | `SERVICE` | serviceId | 호스트 |
| `AI_PICK_REQUEST`, `HOST_INTEREST_RECEIVED` | `null` | `null` | 이동할 화면이 정해지지 않아 `null` |

- `targetType` 값은 `POST`, `RESERVATION`, `CHAT_ROOM`, `SERVICE` 네 가지뿐입니다. 모르는 값이 오면 이동하지 않도록 처리해 주세요.
- **이 기능이 추가되기 전에 만들어진 알림은 `targetType`, `targetId`가 `null`입니다.**
- 견적을 수락해서 생긴 예약에 달린 리뷰의 `REVIEW_RECEIVED`는 서비스가 없어 `null`입니다.

## 10. 옵션 상세 정보 (기준 인원, 편의시설, 수정)

### 필드

| 필드 | 설명 |
|---|---|
| `capacity` | 최대 인원(기존 그대로) |
| `baseCapacity` | 기준 인원. 없으면 `null`. 최대 인원보다 클 수 없음 |
| `amenities` | 편의시설 문자열 배열. 없으면 `[]` |

`baseCapacity`와 `amenities`는 옵션이 나오는 모든 응답에 들어갑니다: 옵션 등록·수정 응답, 서비스 조회 응답의 `options[]`, 옵션 상세 API.

### 등록과 수정

등록은 기존 `POST /api/services/{id}/options` 요청 본문에 두 필드를 추가로 보내면 됩니다(둘 다 선택).

```json
{ "name": "큰방 (복층)", "description": "...", "price": 250000, "capacity": 20,
  "baseCapacity": 12, "amenities": ["바비큐", "주차", "와이파이", "취사 가능"] }
```

수정은 새로 생긴 **`PATCH /api/services/{serviceId}/options/{optionId}`**이고, 요청 본문은 등록과 같습니다. 이름, 설명, 가격, 최대 인원, 기준 인원, 편의시설을 **모두 새 값으로 바꿉니다**(보내지 않은 `baseCapacity`와 `amenities`는 비워집니다). 사진은 그대로 남습니다. 본인 서비스가 아니면 403입니다.

규칙:
- 편의시설은 최대 20개, 하나당 30자 이하입니다. 앞뒤 공백, 빈 값, 중복(대소문자 무시)은 서버가 정리하고 입력한 순서를 유지합니다. 어기면 400입니다.
- **아직 끝나지 않은 예약(대기·확정)이 있는 옵션은 가격을 바꿀 수 없습니다(409).** 예약 금액이 바뀌는 것을 막기 위해서입니다. 이름, 설명, 편의시설, 기준 인원은 바꿀 수 있고 최대 인원을 늘리는 것도 됩니다.
- 이미 예약된 인원보다 최대 인원을 작게 줄이면 409입니다.
- 취소되었거나 이미 끝난 예약은 이 제한에 영향을 주지 않습니다.
- 호스트가 입력한 편의시설은 AI 픽의 키워드 일치(바비큐 등)에도 쓰입니다.

## 옵션 상세 페이지: `GET /api/services/{serviceId}/options/{optionId}`

한 번의 호출로 상세 페이지에 필요한 정보를 줍니다.

```json
{
  "optionId": 5, "name": "큰방 (복층)", "description": "...",
  "price": 250000, "priceUnit": "1박", "capacity": 20, "baseCapacity": 12,
  "amenities": ["바비큐", "주차"],
  "imageUrl": "...", "images": [ { "imageId": 51, "url": "...", "sortOrder": 0 } ],
  "service": { "serviceId": 12, "title": "...", "description": "...", "region": "...",
               "category": "PENSION", "categoryLabel": "펜션", "imageUrl": "...", "images": [ ... ],
               "hostId": 7, "hostName": "...", "averageRating": 4.6, "reviewCount": 18 },
  "bookedPeriods": [ { "startDate": "2026-12-20", "endDate": "2026-12-21" } ],
  "otherOptions": [ { "optionId": 6, "name": "...", "price": 300000, "capacity": 6, "imageUrl": "..." } ]
}
```

- `priceUnit`: 가격이 무엇의 가격인지(펜션 "1박", 전세버스 "1대", 식당 "1인", 워크숍·파티룸 "1일").
- `bookedPeriods`: 앞으로 1년 안에 이미 예약된 기간(대기·확정 예약). `endDate`는 마지막으로 점유하는 날(포함)이고, **숙박은 퇴실일을 점유하지 않아서** 12/20~12/22 예약은 12/20~12/21로 나옵니다. 날짜 선택 화면에서 선택할 수 없는 날을 표시하는 데 쓰세요.
- `otherOptions`: 같은 서비스의 다른 옵션입니다.

## 11. 사진 여러 장

기존 `imageUrl`은 **대표 사진(첫 번째)** 으로 그대로 남아 있어 목록 카드는 바꾸지 않아도 됩니다. 응답에 `images`가 추가됐습니다.

```json
"imageUrl": "https://.../a.png",
"images": [ { "imageId": 31, "url": "https://.../a.png", "sortOrder": 0 },
            { "imageId": 32, "url": "https://.../b.png", "sortOrder": 1 } ]
```

| 동작 | 서비스 | 옵션 |
|---|---|---|
| 여러 장 추가 | `POST /api/services/{id}/images` | `POST /api/services/{id}/options/{optionId}/images` |
| 한 장 삭제 | `DELETE .../images/{imageId}` | 같음 |
| 순서 변경 | `PUT .../images/order` `{ "imageIds": [32, 31] }` (맨 앞이 대표) | 같음 |

- 추가 요청은 `multipart/form-data`이고 **파트 이름은 `images`**(여러 개)입니다. 이전 이름 `files`도 받으며 섞어 보내도 합칩니다.
- **등록하면서 한 번에 올릴 수도 있습니다.** `POST /api/services`, `POST /api/services/{id}/options`에 `multipart/form-data`로 `request`(JSON 파트, **Content-Type을 `application/json`으로 지정**)와 `images`(파일 여러 개)를 보냅니다. 기존 JSON 등록은 그대로 동작합니다.
- 서비스와 옵션 각각 **최대 10장**, 파일 하나 **10MB 이하**, 형식은 jpg, jpeg, png, webp, gif입니다. 한 요청 전체는 60MB까지입니다.
- 여러 장 중 하나라도 형식이 맞지 않으면 **하나도 저장하지 않고** 400입니다. 장수를 넘으면 400, 파일이 너무 크면 413입니다.
- 기존 `POST .../image`(한 장)는 **대표 사진 한 장만 교체**합니다.

자세한 내용은 [service-option-images-and-detail.md](service-option-images-and-detail.md)에 있습니다.

---

## 10/27 이후 추가된 API (아직 연결하지 않았다면)

### 예약 취소와 환불
- `PATCH /api/reservations/{id}/cancel`: 대기·확정 예약을 이용 시작일 전까지 취소합니다. **결제한 예약도 취소할 수 있습니다.** 게스트와 호스트 모두 가능합니다.
- `GET /api/reservations/{id}/refund-preview`: 취소하기 전에 환불 금액을 미리 봅니다. `cancellable`, `paid`, `paidAmount`, `refundPercent`, `refundAmount`, `daysBeforeStart`를 줍니다. 취소할 수 없으면 `cancellable=false`와 `reason`입니다.
- 환불 규정(게스트): 이용 7일 전까지 100%, 3~6일 70%, 1~2일 50%, 당일 0%. 호스트가 취소하면 전액입니다.
- 예약 응답에 `refundAmount`, `refundedAt`이 추가됐고, `paymentStatus`에 **`REFUNDED`(전액 환불), `PARTIAL_REFUNDED`(일부 환불)** 가 생겼습니다. 이 값을 처리하지 않으면 화면에 이상하게 보일 수 있습니다. 환불이 0원이면 `paymentStatus`는 `PAID`로 남고 `reservationStatus`만 `CANCELLED`입니다.
- 이미 취소된 예약은 409, 이용이 시작된 예약은 400입니다.

### 토스페이먼츠 결제 (테스트 키)
- `POST /api/payments/prepare` 응답에 `pgProvider`(`TOSS`), `clientKey`, `customerKey`가 들어옵니다. 결제창(위젯)에 `clientKey`, `customerKey`, `orderId`(=`paymentId`), `amount`를 넘기세요.
- 결제창이 끝나면 돌려주는 `paymentKey`, `orderId`, `amount`로 `POST /api/payments/confirm`을 호출합니다. **`paymentKey`가 필수**이고, 승인에 성공했을 때만 결제 완료와 예약 확정이 처리됩니다.
- 결제창이 돌려준 `amount`가 prepare의 `amount`와 같은지 프론트에서도 확인해 주세요.
- 영수증 응답에 `receiptUrl`이 추가됐고, 결제 수단은 토스가 알려준 실제 수단으로 바뀝니다.
- 서버가 `PAYMENT_PROVIDER=toss`일 때만 위와 같이 동작합니다. 아직 설정하지 않은 서버는 `pgProvider`가 `null`이므로 결제창 없이 바로 confirm을 호출하면 됩니다(기존 방식). 자세한 내용은 [toss-payments.md](toss-payments.md)에 있습니다.

### 요청글 완료 상태
- 요청글 `status`에 `COMPLETED`가 추가됐습니다. 수락한 견적의 예약 결제까지 끝나면 `COMPLETED`가 됩니다(그 전에는 `CLOSED`). 결제까지 끝난 예약을 취소하면 `CLOSED`로 돌아갑니다.

---

## 리뷰를 서비스별로 보기 (11/3 추가)

호스트가 서비스를 여러 개 운영할 때 서비스 상세에 다른 서비스의 리뷰가 섞이던 문제를 위해 두 가지를 추가했습니다.

- **`GET /api/reviews/service/{serviceId}`**: 그 서비스의 리뷰만 줍니다. 정렬은 호스트 리뷰와 같은 `?sort=LATEST|RATING_DESC|RATING_ASC`입니다. 없는 서비스면 404이고, 리뷰가 없으면 빈 배열입니다.
- **리뷰 응답에 `serviceId`, `serviceTitle` 추가**: `GET /api/reviews/host/{hostId}`, `/me`를 포함한 모든 리뷰 응답에 들어갑니다. 견적 수락으로 생긴 예약의 리뷰는 서비스가 없어 둘 다 `null`이고, 서비스별 목록에는 나오지 않습니다(호스트 리뷰에는 나옵니다).

서비스 응답의 `averageRating`과 옵션 상세의 `service.averageRating`, `service.reviewCount`는 **지금도 호스트 전체 기준**입니다. 서비스별 리뷰 목록과 숫자가 다를 수 있으니, 서비스 기준 평점과 개수가 필요하면 알려 주세요.

## 프론트 체크리스트

- [ ] 알림 클릭 시 `targetType`, `targetId`로 이동 (모르는 값이면 이동하지 않음)
- [ ] 옵션 등록·수정 화면에 `baseCapacity`, `amenities` 입력, 옵션 수정은 `PATCH`
- [ ] 옵션 상세 페이지를 `GET .../options/{optionId}`로 연결 (`bookedPeriods`로 선택 불가 날짜 표시)
- [ ] 사진 추가는 파트 이름 `images`, 등록과 함께 올릴 때는 `request` 파트를 `application/json`으로
- [ ] `paymentStatus`의 `REFUNDED`, `PARTIAL_REFUNDED` 처리, 취소 전 `refund-preview` 안내
- [ ] 토스 결제창 연동 시 `paymentKey`로 confirm 호출
- [ ] 서비스 상세의 리뷰는 `GET /api/reviews/service/{serviceId}`로 (호스트 전체 리뷰와 섞이지 않게)
