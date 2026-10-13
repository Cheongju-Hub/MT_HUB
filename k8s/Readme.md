# 로컬에서 테스트하는법

# 사전 준비
* k3d 설치
* helm 설치


# ── 0. 프로젝트 폴더로 이동 ──
cd C:\Users\EZ\Documents\capstone\dev\MT_HUB

# ── 1. 클러스터 새로 만들기 ──
k3d cluster delete mthub
k3d cluster create mthub -p "8081:80@loadbalancer"
kubectl get nodes                                   # Ready 확인

# ── 2. 백엔드 이미지 준비 ──
docker compose build backend
docker tag mt_hub-backend:latest mt_hub-backend:local
k3d image import mt_hub-backend:local -c mthub

# ── 3. 네임스페이스 ──
kubectl apply -f k8s/00-namespace.yml

# ── 4. ESO 설치 ──
helm repo add external-secrets https://charts.external-secrets.io
helm repo update
helm install external-secrets external-secrets/external-secrets -n external-secrets --create-namespace
kubectl get pods -n external-secrets -w             # 3개 Running 되면 Ctrl+C

# ── 5. 액세스 키 Secret (쿠버네티스 시크aws-dev-creds) ──
# 지우기 - kubectl delete secret aws-dev-creds -n mthub

$ak  = Read-Host "Access key ID"
$sec = Read-Host "Secret access key" -AsSecureString
$sk  = [Net.NetworkCredential]::new('', $sec).Password
kubectl create secret generic aws-dev-creds -n mthub --from-literal=access-key=$ak --from-literal=secret-access-key=$sk
Remove-Variable ak, sk, sec
kubectl get secret aws-dev-creds -n mthub           # DATA 2 확인

이건 AWS 키 담당자한테 물어볼것

# ── 6. ESO 매니페스트 적용 및 확인 ──
kubectl apply -f k8s/eso/
kubectl get secretstore -n mthub                    # READY True
kubectl get externalsecret -n mthub                 # SecretSynced
kubectl get secret mthub-db -n mthub -o go-template='{{.data.POSTGRES_PASSWORD | base64decode}}'   # 1234

# ── 7. 앱 배포 ──
kubectl apply -f k8s/
kubectl get pods -n mthub -w                        # db-0, backend 모두 Running 되면 Ctrl+C
kubectl logs -n mthub deploy/backend --tail=50      # Flyway, Started 메시지 확인

# ── 8. 동작 확인 ──
curl.exe http://localhost:8081/api/<인증 없이 호출 가능한 경로>