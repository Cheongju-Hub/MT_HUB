# 운영 GET 응답 저장 (로그인 + GET만, 쓰기 없음) — prod_replay_test.dart가 재생한다 (Q349)
# 실행: powershell -ExecutionPolicy Bypass -File frontend/test/tools/prod_snapshot.ps1 -Account demo-guest-1
# frontend 폴더에서 실행. build/prod_snapshot/<계정>/missing.txt 의 경로를 받아 같은 폴더에 저장한다
param(
  [string]$Account = 'demo-guest-1',
  [string]$Password = 'spacehub2026',  # test/tools/demo_tools.dart 의 demoPassword
  [string]$Base = 'https://capstone.minseok.page/api'
)
$dir = "build/prod_snapshot/$Account"
New-Item -ItemType Directory -Force $dir | Out-Null
function Name($method, $pq) { ("${method}_$pq" -replace '[^A-Za-z0-9]', '_') + '.json' }
$body = @{ email = "$Account@spacehub.test"; password = $Password } | ConvertTo-Json
$login = Invoke-WebRequest -UseBasicParsing -Method Post -Uri "$Base/users/login" -ContentType 'application/json' -Body $body
[IO.File]::WriteAllBytes((Join-Path (Resolve-Path $dir) 'login.json'), $login.RawContentStream.ToArray())
$t = ([Text.Encoding]::UTF8.GetString($login.RawContentStream.ToArray()) | ConvertFrom-Json).data.token
$h = @{ Authorization = "Bearer $t" }
$paths = @()
if (Test-Path "$dir/missing.txt") { $paths = Get-Content "$dir/missing.txt" | Where-Object { $_ -and $_ -ne 'LOGIN' } }
$saved = 0; $failed = 0
foreach ($pq in $paths) {
  try {
    $r = Invoke-WebRequest -UseBasicParsing -Uri "$Base$pq" -Headers $h
    [IO.File]::WriteAllBytes((Join-Path (Resolve-Path $dir) (Name 'GET' $pq)), $r.RawContentStream.ToArray())
    $saved++
  } catch {
    # 서버가 오류를 주면 그 오류 응답을 그대로 저장한다 (앱이 오류를 어떻게 보여 주는지도 재생된다)
    $resp = $_.Exception.Response
    if ($resp) {
      $ms = New-Object IO.MemoryStream; $resp.GetResponseStream().CopyTo($ms)
      [IO.File]::WriteAllBytes((Join-Path (Resolve-Path $dir) (Name 'GET' $pq)), $ms.ToArray())
    }
    "GET $pq 실패: $($_.Exception.Message)"; $failed++
  }
}
"login 저장, GET $saved 개 저장, 실패 $failed 개 → $dir"
