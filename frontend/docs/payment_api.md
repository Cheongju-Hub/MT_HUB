# 결제 — 백엔드 연동 명세

## 화면 흐름

1. 예약 생성: 기존 `POST /reservations`를 그대로 써요.
2. 결제 화면에서 주문을 확인하고, 결제 수단을 고르고, 약관에 동의해요.
3. 결제 준비: `POST /payments/prepare` ← **신규**
4. PG 결제창: 프론트의 `PaymentGateway.request()`가 띄워요. PG를 붙이기 전에는 이 단계를 건너뛰어요.
5. 결제 승인: `POST /payments/confirm` ← **신규**
6. 완료 화면에 영수증이 나와요.

결제는 두 곳에서 시작돼요.

- 서비스 상세에서 **예약하고 결제하기**를 누를 때
- 마이 > 예약 내역에서 **결제하기**를 누를 때

결제 화면에서 그냥 나가도 예약은 `PENDING` 상태로 남아요. 나중에 예약 내역에서 다시 결제할 수 있어요.

프론트 코드 위치:

| 내용 | 파일 |
|---|---|
| API 호출 | `lib/services/api_service.dart` → `preparePayment`, `confirmPayment` |
| PG 결제창 | `lib/services/payment_gateway.dart` |
| 데이터 모델 | `lib/models/payment.dart` |
| 화면 | `lib/screens/checkout_page.dart` |

공통 규칙은 기존 API와 같아요.

- 응답 형식: `{ "success": true, "data": ..., "message": "..." }`
- 인증 헤더: `Authorization: Bearer <JWT>`
- `success: false`이면 프론트가 `message`를 그대로 사용자에게 보여줘요. 사용자가 읽을 수 있는 문장으로 써 주세요.

Mock 모드(`--dart-define=MOCK_MODE=true`)로 실행하면 서버 없이 결제 과정 전체가 가짜로 진행돼요.

---

## 결제 수단 코드

| code | 화면 표시 | 추가 값 |
|---|---|---|
| `KAKAOPAY` | 카카오페이 | 없음 |
| `NAVERPAY` | 네이버페이 | 없음 |
| `TOSSPAY` | 토스페이 | 없음 |
| `CARD` | 신용·체크카드 | `cardCompany`, `installment` |
| `TRANSFER` | 계좌이체 | 없음 (은행은 PG 결제창에서 선택) |
| `MOBILE` | 휴대폰 결제 | 없음 |

- `cardCompany` 값: `신한`, `삼성`, `현대`, `KB국민`, `롯데`, `하나`, `우리`, `NH농협`, `BC`
- `installment` 값: `0`(일시불), `2`~`6`. 할부는 5만원 이상일 때만 선택할 수 있어요.

---

## 1. 결제 준비: `POST /api/payments/prepare`

결제 주문을 만들고 금액을 확정해요. **금액은 반드시 서버가 예약 정보로 다시 계산해 주세요.**

**요청**

```json
{
  "reservationId": 42,
  "method": "CARD",
  "amount": 250000,
  "cardCompany": "신한",
  "installment": 0
}
```

`cardCompany`와 `installment`는 `CARD`일 때만 와요.

**응답 `data`**

```json
{
  "paymentId": "pay_20261017_0001",
  "amount": 250000,
  "orderName": "가평 숲속 독채 펜션 · 독채 1박",
  "pgProvider": null,
  "clientKey": null
}
```

| 필드 | 설명 |
|---|---|
| `paymentId` | 우리 서버의 결제 주문번호예요. PG에 넘기는 주문 ID로 쓰고, 영수증에도 표시돼요. |
| `amount` | 서버가 확정한 금액이에요. 화면에 보이는 금액과 다르면 프론트가 결제를 멈추고 "금액이 변경됐어요"라고 안내해요. |
| `pgProvider` | `null`이면 PG 결제창 없이 바로 승인 단계로 넘어가요(테스트 단계). PG를 붙이면 `"TOSS"`나 `"PORTONE"` 등을 넣어 주세요. |
| `clientKey` | PG SDK가 쓰는 공개 키예요. PG를 붙일 때만 필요해요. |

이럴 때는 실패로 응답해 주세요.

- 이미 결제된 예약이에요.
- 취소된 예약이에요.
- 다른 사람의 예약이에요.

---

## 2. 결제 승인: `POST /api/payments/confirm`

PG에서 인증이 끝나면 서버가 PG에 최종 승인을 요청해요.

**요청**

```json
{
  "paymentId": "pay_20261017_0001",
  "paymentKey": "tgen_20261017...",
  "amount": 250000
}
```

`paymentKey`는 PG가 발급하는 값이에요. 포트원을 쓰면 `txId`가 여기에 들어가요. `pgProvider`가 `null`인 테스트 단계에서는 이 필드가 빠져요.

**서버 처리 순서**

1. `paymentId`의 금액과 요청 `amount`가 같은지 확인해요.
2. PG 승인 API를 호출해요.
3. 결제 상태를 `PAID`로 바꿔요.
4. 예약 상태를 `paymentStatus=PAID`, `reservationStatus=CONFIRMED`로 바꿔요.
5. 호스트에게 알림을 보내요(기존 `RESERVATION_CONFIRMED` 사용).

**응답 `data`**

```json
{
  "paymentId": "pay_20261017_0001",
  "reservationId": 42,
  "method": "CARD",
  "methodDetail": "신한카드 · 일시불",
  "amount": 250000,
  "approvedAt": "2026-10-17T14:32:10",
  "receiptUrl": "https://..."
}
```

- `methodDetail`과 `receiptUrl`은 없어도 돼요.
- 같은 `paymentId`로 승인 요청이 두 번 오면, 두 번째 요청에는 이미 승인된 결과를 그대로 돌려주세요. 네트워크 재시도 때문에 중복 승인되는 걸 막기 위해서예요.

---

## 3. 기존 API 변경 사항

- `PATCH /reservations/{id}/pay`는 **프론트에서 더 이상 호출하지 않아요.** 위 두 API로 대체됐어요.
- `GET /reservations/me`와 `GET /reservations/host/me`의 `paymentStatus`(`PENDING`/`PAID`)는 지금처럼 계속 주세요. 예약 목록에서 결제 버튼과 결제완료 표시가 이 값을 보고 정해져요.

---

## 4. PG를 붙일 때 (나중에)

| 담당 | 할 일 |
|---|---|
| 백엔드 | prepare 응답에 `pgProvider`와 `clientKey`를 넣고, confirm 단계에서 PG 승인 API를 호출해요. |
| 프론트 | `payment_gateway.dart`의 `request()` 안에서 PG SDK를 호출하고, 성공 시 받은 `paymentKey`를 돌려줘요. 다른 코드는 바꿀 필요가 없어요. |

사용자가 PG 결제창을 닫은 경우, 프론트는 `PaymentException(canceled: true)`로 처리해서 "결제를 취소했어요"만 안내해요. 서버 호출은 하지 않아요.
