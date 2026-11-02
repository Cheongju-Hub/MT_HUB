# 운영 시크릿/환경변수 체크리스트

develop 에 푸시하면 백엔드(GHCR → ArgoCD)와 프론트(Vercel)가 자동 배포돼요. **푸시 전에** 아래를 확인해 주세요.

## 1. 푸시 전 필수

| 항목 | 위치 | 내용 |
|---|---|---|
| `JWT_SECRET` | AWS `mthub/prod/be` 의 `jwt_secret` | **32바이트(영문 32자) 이상**이어야 해요. 짧으면 백엔드가 기동 단계에서 죽어요 (배포가 `Recreate` 라 그동안 서비스 중단). 짧다면 새 값으로 교체 |
| `FRONTEND_ORIGINS` | `k8s/kustomization.yml` 의 `backend-config` literals | Vercel 운영 주소(쉼표로 여러 개). 소셜 로그인 결과를 이 주소로만 전달해요. 비워 두면 모든 주소로 전달돼서 위험 (예: `FRONTEND_ORIGINS=https://xxx.vercel.app`) |

## 2. 외부 연동 키 (AWS Secrets Manager `mthub/prod/integrations`, 리전 ap-southeast-2)

JSON 키/값으로 아래 이름 그대로 넣어요. 쓰는 항목만 넣으면 되고, 없는 기능만 꺼져요 (백엔드 기동에는 영향 없음).

```
OPENAI_API_KEY
OAUTH_KAKAO_CLIENT_ID, OAUTH_KAKAO_CLIENT_SECRET   (Client Secret 을 켜지 않았으면 생략)
OAUTH_NAVER_CLIENT_ID, OAUTH_NAVER_CLIENT_SECRET
OAUTH_GOOGLE_CLIENT_ID, OAUTH_GOOGLE_CLIENT_SECRET
TOSS_CLIENT_KEY, TOSS_SECRET_KEY                   (토스페이먼츠 결제를 켤 때, test_ 로 시작하는 테스트 키)
```

- `k8s/external-secret-integrations.yml` 이 이 시크릿을 읽어 `mthub-integrations` Secret 을 만들고, backend 가 선택적으로 주입받아요.
- ESO 가 쓰는 AWS 권한이 이 시크릿 읽기를 포함해야 해요 (`mthub/prod/*` 와일드카드면 OK).
- 값을 바꾼 뒤 ESO 갱신 주기가 1시간이라, 바로 반영하려면 backend 파드를 재시작해요.

### 토스페이먼츠 결제 켜기

기본은 PG 없이 서버가 바로 승인하는 `mock` 입니다. 토스 테스트 결제를 켜려면 **순서대로** 해 주세요.

1. AWS `mthub/prod/integrations` 에 `TOSS_CLIENT_KEY`, `TOSS_SECRET_KEY` 를 넣고 backend 파드를 재시작해 반영합니다.
2. 그다음 `k8s/kustomization.yml` 의 ConfigMap 에 `PAYMENT_PROVIDER=toss` 를 추가합니다.

순서가 반대면(키 없이 `toss` 선택) 서버가 기동하지 않습니다. 자세한 내용은 `docs/toss-payments.md` 를 참고하세요.

## 3. 소셜 로그인 콘솔 등록

Redirect URI 를 아래 그대로 등록해요 (한 글자라도 다르면 실패).

- 카카오: `https://capstone.minseok.page/api/oauth/kakao/callback` (카카오 로그인 활성화, 동의항목 닉네임)
- 네이버: `https://capstone.minseok.page/api/oauth/naver/callback` (개발 중에는 멤버 관리에 등록한 아이디만 로그인 가능, 전체 공개는 검수 필요)
- 구글: `https://capstone.minseok.page/api/oauth/google/callback` (동의 화면이 테스트 상태면 테스트 사용자만 가능, 전체 공개는 프로덕션으로 게시)

## 4. 알아둘 점

- 배포 후 기존 로그인 사용자는 한 번 다시 로그인해야 해요 (토큰 구조 변경).
- IP별 호출 한도(로그인 분당 30 등)는 `X-Forwarded-For` 로 실제 IP 를 구분해요. 프록시(traefik)가 이를 전달하지 않아 모두 같은 IP 로 보이면 한도를 함께 쓰게 되고, 이때 백엔드 로그에 `IP별 호출 한도 초과` 경고가 남아요. 응급으로 `AUTH_RATE_LIMIT_ENABLED=false` 로 끌 수 있어요.
- OpenAI 대시보드에서 월 사용 한도를 설정해 주세요.

## 5. 배포 후 확인

1. 백엔드 로그에 기동 오류가 없는지 (`JWT_SECRET` 관련 오류 여부).
2. 로그인/로그아웃, 소셜 로그인 3종, AI 픽(키를 넣은 경우) 직접 한 번씩.
