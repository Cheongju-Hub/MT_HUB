# AWS 배포 가이드

MT_HUB을 AWS에 테스트 배포하기 위한 순서입니다. 아래 명령어는 로컬에 `aws` CLI가 설치되고 `aws configure`로 자격증명이 설정돼 있다는 전제로 작성했습니다.

**구성**: RDS(PostgreSQL) + App Runner(백엔드 컨테이너) + S3(업로드 이미지) + S3 정적 호스팅 또는 Amplify(프론트엔드)

리전은 전부 `ap-northeast-2`(서울)로 통일했습니다 — 다른 리전을 쓸 경우 아래 명령어의 `--region` 값과 `application.yaml`의 `FILE_S3_REGION` 기본값을 맞춰서 바꿔주세요.

---

## 0. 사전 준비

```bash
aws configure          # Access Key / Secret / region(ap-northeast-2) / output(json)
aws sts get-caller-identity   # 자격증명 확인
```

## 1. RDS PostgreSQL 생성

```bash
aws rds create-db-instance \
  --db-instance-identifier mthub-db \
  --db-instance-class db.t4g.micro \
  --engine postgres \
  --engine-version 16 \
  --master-username postgres \
  --master-user-password '<강력한 비밀번호로 교체>' \
  --allocated-storage 20 \
  --publicly-accessible \
  --backup-retention-period 1 \
  --db-name mt_hub \
  --region ap-northeast-2
```

- `--publicly-accessible`는 테스트 편의용입니다. 실제로는 App Runner의 VPC 커넥터를 붙여 프라이빗으로 두는 게 맞지만, 테스트 배포 범위에서는 생략했습니다.
- 생성 후 보안 그룹 인바운드 규칙에 App Runner가 사용할 아웃바운드 IP(또는 `0.0.0.0/0`, 테스트용 한정)에서 5432 포트를 열어줘야 합니다.
- 완료까지 5~10분 소요됩니다:
  ```bash
  aws rds wait db-instance-available --db-instance-identifier mthub-db
  aws rds describe-db-instances --db-instance-identifier mthub-db \
    --query 'DBInstances[0].Endpoint.Address' --output text
  ```
  이 엔드포인트 값을 아래 `DB_URL`에 사용합니다: `jdbc:postgresql://<엔드포인트>:5432/mt_hub`

## 2. 업로드 이미지용 S3 버킷

```bash
aws s3api create-bucket \
  --bucket mthub-uploads-<고유suffix> \
  --region ap-northeast-2 \
  --create-bucket-configuration LocationConstraint=ap-northeast-2

# 업로드된 이미지를 게스트/호스트 앱이 바로 볼 수 있어야 하므로 퍼블릭 읽기 허용
aws s3api put-public-access-block \
  --bucket mthub-uploads-<고유suffix> \
  --public-access-block-configuration BlockPublicPolicy=false,RestrictPublicBuckets=false,BlockPublicAcls=false,IgnorePublicAcls=false

aws s3api put-bucket-policy --bucket mthub-uploads-<고유suffix> --policy '{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "PublicRead",
    "Effect": "Allow",
    "Principal": "*",
    "Action": "s3:GetObject",
    "Resource": "arn:aws:s3:::mthub-uploads-<고유suffix>/*"
  }]
}'
```

버킷 이름(`<고유suffix>`)은 전역에서 유일해야 합니다 (예: `mthub-uploads-prod-2026`).

## 3. 백엔드 이미지를 ECR에 푸시

```bash
aws ecr create-repository --repository-name mthub-backend --region ap-northeast-2

aws ecr get-login-password --region ap-northeast-2 | \
  docker login --username AWS --password-stdin <계정ID>.dkr.ecr.ap-northeast-2.amazonaws.com

# 이 저장소 루트(backend/)에서
docker build -t mthub-backend .
docker tag mthub-backend:latest <계정ID>.dkr.ecr.ap-northeast-2.amazonaws.com/mthub-backend:latest
docker push <계정ID>.dkr.ecr.ap-northeast-2.amazonaws.com/mthub-backend:latest
```

## 4. App Runner에 S3 접근 권한(IAM 역할) 부여

App Runner 태스크가 자격증명 파일 없이 S3에 업로드할 수 있도록 인스턴스 역할을 만듭니다.

```bash
aws iam create-role --role-name mthub-apprunner-instance-role \
  --assume-role-policy-document '{
    "Version": "2012-10-17",
    "Statement": [{"Effect": "Allow", "Principal": {"Service": "tasks.apprunner.amazonaws.com"}, "Action": "sts:AssumeRole"}]
  }'

aws iam put-role-policy --role-name mthub-apprunner-instance-role \
  --policy-name mthub-s3-access \
  --policy-document '{
    "Version": "2012-10-17",
    "Statement": [{"Effect": "Allow", "Action": ["s3:PutObject", "s3:GetObject"], "Resource": "arn:aws:s3:::mthub-uploads-<고유suffix>/*"}]
  }'
```

App Runner에 ECR pull 권한도 필요합니다 (콘솔에서 서비스 생성 시 "ECR 액세스 역할"을 자동으로 만들어주므로 CLI에서는 생략 가능 — 5단계 참고).

## 5. App Runner 서비스 생성

CLI보다 **콘솔**에서 하는 걸 권장합니다 (ECR 액세스 역할 자동 생성, 환경변수 입력 UI가 훨씬 편함):

1. App Runner 콘솔 → Create service → Container registry → 3단계에서 푸시한 ECR 이미지 선택
2. Deployment settings → 방금 만든 인스턴스 역할(`mthub-apprunner-instance-role`) 선택
3. Environment variables — 아래 표 전부 입력:

| 변수 | 값 |
|---|---|
| `PORT` | `8080` |
| `DB_URL` | `jdbc:postgresql://<RDS 엔드포인트>:5432/mt_hub` |
| `DB_USERNAME` | `postgres` |
| `DB_PASSWORD` | (1단계에서 설정한 비밀번호) |
| `JWT_SECRET` | 새로 생성한 임의의 긴 문자열 — **절대 코드의 기본값을 그대로 쓰지 말 것** (이미 GitHub에 공개돼 있음) |
| `FILE_STORAGE_TYPE` | `s3` |
| `FILE_S3_BUCKET` | `mthub-uploads-<고유suffix>` |
| `FILE_S3_REGION` | `ap-northeast-2` |
| `OAUTH_KAKAO_CLIENT_ID` / `_CLIENT_SECRET` | 기존 값 |
| `OAUTH_KAKAO_REDIRECT_URI` | `https://<App Runner 도메인>/api/oauth/kakao/callback` |
| `OAUTH_NAVER_*`, `OAUTH_GOOGLE_*` | 카카오와 동일한 패턴 |

4. Health check path: `/actuator/health`가 없으므로 `/`로 지정하거나, 간단한 헬스체크 엔드포인트를 하나 추가해도 좋습니다 (현재 프로젝트엔 Actuator 의존성이 없음 — 필요하면 알려주세요, `spring-boot-starter-actuator` 추가하는 정도의 작은 작업입니다).
5. 배포 완료 후 App Runner가 주는 도메인(`https://xxxx.ap-northeast-2.awsapprunner.com`)을 확인합니다. **3단계의 OAuth redirect URI를 이 값으로 다시 채워서 서비스를 업데이트**해야 합니다.

**배포 후 카카오/네이버/구글 개발자 콘솔에도** 이 도메인 기준 redirect URI를 등록해야 실제 로그인이 됩니다 (코드/AWS 설정과 무관하게 각 제공자 콘솔에서 별도로 해야 하는 작업).

## 6. 프론트엔드 빌드 & 배포 (S3 정적 호스팅)

```bash
# frontend/ 에서
flutter build web --release \
  --dart-define=API_BASE_URL=https://<App Runner 도메인>/api \
  --dart-define=WS_BASE_URL=wss://<App Runner 도메인>/ws-chat

aws s3 mb s3://mthub-frontend-<고유suffix> --region ap-northeast-2
aws s3 website s3://mthub-frontend-<고유suffix> --index-document index.html

aws s3api put-public-access-block \
  --bucket mthub-frontend-<고유suffix> \
  --public-access-block-configuration BlockPublicPolicy=false,RestrictPublicBuckets=false,BlockPublicAcls=false,IgnorePublicAcls=false

aws s3api put-bucket-policy --bucket mthub-frontend-<고유suffix> --policy '{
  "Version": "2012-10-17",
  "Statement": [{"Sid": "PublicRead", "Effect": "Allow", "Principal": "*", "Action": "s3:GetObject", "Resource": "arn:aws:s3:::mthub-frontend-<고유suffix>/*"}]
}'

aws s3 sync build/web s3://mthub-frontend-<고유suffix>/ --delete
```

접속 URL: `http://mthub-frontend-<고유suffix>.s3-website.ap-northeast-2.amazonaws.com`

**주의**: 이 URL은 `http://`입니다. 백엔드는 App Runner가 `https://`로 서빙하므로, 브라우저가 이 조합 자체는 막지 않지만(프론트가 http여도 https API 호출은 가능) 소셜 로그인 팝업의 `postMessage` 등에서 찜찜하면 CloudFront를 앞에 붙여 https로 통일하는 걸 권장합니다. 테스트 배포 범위에서는 없어도 동작합니다.

재배포할 때마다 `flutter build web` → `aws s3 sync` 두 줄만 반복하면 됩니다.

---

## 체크리스트 요약

- [ ] RDS 생성 + 보안그룹에서 App Runner 접근 허용
- [ ] S3 업로드 버킷 생성 + 퍼블릭 읽기 정책
- [ ] ECR에 백엔드 이미지 푸시
- [ ] App Runner 인스턴스 역할(S3 접근) 생성
- [ ] App Runner 서비스 생성 + 위 표의 환경변수 전부 입력
- [ ] `JWT_SECRET`을 코드 기본값이 아닌 새 값으로 설정했는지 확인
- [ ] App Runner 도메인 확정 후 OAuth redirect URI 재설정 (App Runner 환경변수 + 카카오/네이버/구글 콘솔 양쪽 다)
- [ ] 프론트 빌드 시 `--dart-define`으로 실제 App Runner 도메인 지정
- [ ] 프론트 S3 버킷 생성 + 정적 호스팅 활성화 + 빌드 결과물 업로드
