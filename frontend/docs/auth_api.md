# 인증 — 토큰 갱신, 로그아웃 연동 명세

액세스 토큰을 짧게(30분) 쓰고, 만료되면 리프레시 토큰으로 새로 받는 방식이에요. 프론트 구현은 `lib/services/api_service.dart`(`_request`, `_refreshSession`, `logout`)와 `lib/models/user_session.dart`에 있어요.

공통 규칙은 기존 API와 같아요 (`{ "success": ..., "data": ..., "message": ... }`).

## 로그인, 가입 응답 (`POST /api/users/login`, 소셜 로그인 팝업 메시지도 같은 모양)

```json
{
  "userId": 7,
  "email": "user@example.com",
  "name": "홍길동",
  "token": "eyJ...",          // 액세스 토큰 — 모든 요청의 Authorization: Bearer 에 사용
  "refreshToken": "kXq...",    // 액세스 토큰이 만료됐을 때 새 토큰을 받는 데 사용 (14일)
  "expiresIn": 1800            // 액세스 토큰 유효 시간(초)
}
```

- 로그인 실패는 항상 `401` + "이메일 또는 비밀번호가 올바르지 않아요" 예요 (없는 이메일과 틀린 비밀번호를 구분하지 않아요).
- 한 계정에서 10분 안에 5번 실패하면 `429` + "로그인 시도가 너무 많아요..."를 줘요. 맞는 비밀번호도 잠시 막혀요. 프론트는 `ApiService.lastAuthError`로 이 문구를 그대로 보여줘요.
- IP별 한도(로그인 분당 30, 가입 시간당 60, 갱신 분당 60)를 넘으면 `429`예요.

## 토큰 갱신 `POST /api/auth/refresh`

```json
// 요청 (Authorization 헤더 없이)
{ "refreshToken": "kXq..." }
// 응답 data
{ "token": "eyJ...", "refreshToken": "새 토큰", "expiresIn": 1800 }
```

- **리프레시 토큰은 한 번 쓰면 새 것으로 교체돼요.** 응답의 `refreshToken`을 반드시 저장하세요. 이전 토큰은 더 못 써요.
- `401` 이면 로그인 화면으로 보내세요 (토큰이 만료됐거나 폐기됐어요).
- 프론트는 요청 전에 만료 1분 전이면 미리 갱신하고, 요청이 `401`로 실패하면 한 번 갱신한 뒤 같은 요청을 다시 보내요. 여러 요청이 동시에 만료돼도 갱신은 한 번만 해요.

## 로그아웃 `POST /api/auth/logout`

```json
// 요청 (Authorization 헤더에 쓰던 액세스 토큰)
{ "refreshToken": "kXq..." }
```

- 리프레시 토큰이 폐기되고, 쓰던 액세스 토큰도 만료 전에 바로 막혀요.
- 이미 로그아웃했거나 토큰이 없어도 성공(200)으로 응답해요. 프론트는 서버 호출이 실패해도 로컬 로그아웃은 끝내요.
- 로그아웃할 때 소켓 연결도 끊으세요 (소켓은 연결할 때 한 번 인증해요).

## 비밀번호 변경 `PATCH /api/users/me/password`

응답 data가 새 토큰 묶음(`token`, `refreshToken`, `expiresIn`)이에요. 다른 기기의 로그인은 모두 끊기고, 지금 기기는 이 새 토큰으로 계속 쓰면 돼요. 프론트는 응답으로 받은 토큰을 바로 저장해요.

## 실시간 소켓 권한

- 연결(CONNECT)할 때 `Authorization: Bearer <액세스 토큰>`을 보내요. 만료된 토큰이면 연결이 거부돼서, 프론트는 연결 전에 만료 여부를 확인해 미리 갱신해요.
- 구독할 수 있는 주소: 내 방(`/topic/chatrooms/{방번호}`, 그 방의 참여자만), `/user/queue/messages`, `/user/queue/notifications`. 그 밖의 주소나 남의 방을 구독하면 오류(ERROR 프레임)로 연결이 끊겨요.
- 보낼 수 있는 주소: `/app/chatrooms/{방번호}/messages` 만.

## 배포 설정

- `FRONTEND_ORIGINS`: 소셜 로그인 결과를 받을 프론트 주소(쉼표로 여러 개, 예: `https://spacehub.vercel.app`). 설정하지 않으면 모든 주소로 보내서 위험해요. **프론트를 배포하는 도메인을 반드시 넣어 주세요.** 주소가 다르면 소셜 로그인 팝업이 결과를 전달하지 못해요.
- `JWT_SECRET`: 32바이트 이상의 새 값.
