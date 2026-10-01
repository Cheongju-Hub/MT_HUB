# 배포 구조 문서

관련 결정: [ADR-0001](./adr/0001-cloud-provider-aws.md)(AWS 채택), [ADR-0002](./adr/0002-eks-container-orchestration.md)(EKS 채택)

이 문서는 백엔드 Spring Boot 애플리케이션 1개와 PostgreSQL 데이터베이스 1개를 AWS에 배포하는 구조와 절차를 담는다. 프론트엔드는 별도로 Vercel에 배포한다.

## 1. 전체 배포 아키텍처

```mermaid
flowchart LR
    User[사용자] --> Vercel[Vercel<br/>프론트엔드]
    Dev[개발자] -- push --> GH[GitHub<br/>코드 + Actions]

    subgraph AWS["AWS"]
        ECR[(ECR<br/>이미지 저장소)]
        App[Spring Boot<br/>EKS Fargate]
        DB[(PostgreSQL<br/>RDS)]
    end

    GH -- "build & push" --> ECR
    GH -- deploy --> App
    Vercel -- "API 호출" --> App
    App --> DB
```

### 구성요소 요약

| 구성요소 | 역할 |
|---|---|
| GitHub | 소스 코드 저장소 겸 CI/CD(GitHub Actions) 실행 환경 |
| ECR | 빌드된 Spring Boot 컨테이너 이미지 저장소 |
| EKS (Fargate) | Spring Boot 컨테이너 1개를 실행하는 런타임 |
| RDS (PostgreSQL) | 애플리케이션 데이터베이스 |
| Vercel | 프론트엔드 배포. 백엔드와 독립적으로 배포되며 API만 호출한다 |

## 2. CI/CD 파이프라인 흐름

```mermaid
sequenceDiagram
    participant Dev as 개발자
    participant GH as GitHub Actions
    participant ECR as ECR
    participant EKS as EKS

    Dev->>GH: main 브랜치 push
    GH->>GH: ./gradlew test & docker build
    GH->>ECR: docker push (tag: git sha)
    GH->>EKS: helm upgrade --install
    EKS-->>GH: 롤아웃 완료
```

이미지 태그는 `latest` 대신 Git 커밋 SHA를 사용해, 롤백 시 특정 버전을 명확히 지정할 수 있게 한다.

프론트엔드는 Vercel의 GitHub 연동으로 자동 배포되므로 위 파이프라인과 분리해 운영한다.

## 3. Helm 차트 구조

```
backend-chart/
├── Chart.yaml
├── values.yaml
└── templates/
    ├── deployment.yaml
    ├── service.yaml
    └── ingress.yaml
```

`values.yaml` 예시:

```yaml
image:
  repository: <account-id>.dkr.ecr.ap-northeast-2.amazonaws.com/cjhb-backend
  tag: latest

replicaCount: 1

service:
  port: 80
  targetPort: 8080

ingress:
  enabled: true
  className: alb

env:
  SPRING_PROFILES_ACTIVE: prod
```

## 4. 최초 배포 절차

### 4.1 사전 준비

```bash
aws --version
eksctl version
kubectl version --client
helm version

aws configure   # Access Key / Secret Key / Region(ap-northeast-2)
```

### 4.2 EKS 클러스터 생성

```bash
eksctl create cluster \
  --name cjhb-cluster \
  --region ap-northeast-2 \
  --fargate

aws eks update-kubeconfig --name cjhb-cluster --region ap-northeast-2
kubectl get svc   # 정상 연결 확인
```

### 4.3 RDS(PostgreSQL) 생성

EKS와 같은 VPC에 PostgreSQL 인스턴스 1개를 생성하고, 보안 그룹에서 클러스터로부터의 5432 포트 접근만 허용한다.

### 4.4 ECR 리포지토리 생성

```bash
aws ecr create-repository \
  --repository-name cjhb-backend \
  --region ap-northeast-2
```

### 4.5 Spring Boot Dockerfile

```dockerfile
# 1단계: 빌드
FROM eclipse-temurin:17-jdk-jammy AS build
WORKDIR /app
COPY gradlew .
COPY gradle gradle
COPY build.gradle settings.gradle ./
COPY src src
RUN ./gradlew bootJar -x test

# 2단계: 실행
FROM eclipse-temurin:17-jre-jammy
WORKDIR /app
COPY --from=build /app/build/libs/*.jar app.jar
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "app.jar"]
```

### 4.6 이미지 빌드 & 푸시 (최초 수동 배포)

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGION=ap-northeast-2
REPO=$ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com/cjhb-backend

aws ecr get-login-password --region $REGION \
  | docker login --username AWS --password-stdin $REPO

docker build -t $REPO:latest .
docker push $REPO:latest
```

### 4.7 Helm 차트로 배포

```bash
helm upgrade --install cjhb-backend ./backend-chart \
  --set image.tag=<git-sha 또는 latest>
```

### 4.8 배포 확인

```bash
kubectl get pods
kubectl get ingress
curl http://<alb-dns-name>/actuator/health
```

### 4.9 롤백

```bash
helm history cjhb-backend
helm rollback cjhb-backend <REVISION>
```

## 5. 환경변수 / Secret 관리

- DB 접속정보, JWT 시크릿 등은 리포지토리에 평문으로 커밋하지 않는다.
- GitHub Actions Secrets에 저장하고 배포 시 Helm `--set`으로 주입한다.
- GitHub Actions ↔ AWS 인증은 장기 Access Key 대신 GitHub OIDC + IAM Role(`aws-actions/configure-aws-credentials`)을 사용한다.

## 6. 남은 과제

- 실제 도메인 확정 후 HTTPS(ACM 인증서) 연결
- Vercel 환경변수(백엔드 API 주소) 설정 및 CORS 허용 도메인 확정
- 트래픽 증가 시 replica 수 및 RDS 인스턴스 사양 재검토
