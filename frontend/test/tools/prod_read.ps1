# 운영 서버 읽기 전용 점검 (로그인 + GET만, 쓰기 없음) — Q334
# 이 PC엔 python·node가 없고 PS 5.1 Invoke-RestMethod는 한글을 깨뜨려서 Invoke-WebRequest 바이트를 UTF-8로 푼다
# 실행: powershell -ExecutionPolicy Bypass -File frontend/test/tools/prod_read.ps1 [-Email demo-host-2@spacehub.test]
# AI 픽(/ai-pick/matches)은 POST라 여기서 부르지 않는다
param(
  [string]$Email = 'demo-guest-1@spacehub.test',
  [string]$Password = 'spacehub2026',  # test/tools/demo_tools.dart 의 demoPassword
  [string]$Base = 'https://capstone.minseok.page/api'
)
function U($r) { [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()) }
function Get-Api($path) {
  try { ((U (Invoke-WebRequest -UseBasicParsing -Uri "$Base$path" -Headers $script:h)) | ConvertFrom-Json).data }
  catch { "GET $path 실패: $($_.Exception.Message)" }
}
$body = @{ email = $Email; password = $Password } | ConvertTo-Json
$t = ((U (Invoke-WebRequest -UseBasicParsing -Method Post -Uri "$Base/users/login" -ContentType 'application/json' -Body $body)) | ConvertFrom-Json).data.token
$script:h = @{ Authorization = "Bearer $t" }

$posts = @(Get-Api '/posts')
$e2eP = @($posts | Where-Object { "$($_.title)".StartsWith('e2e ') })
"== 요청 $($posts.Count)건 (e2e $($e2eP.Count)) — e2e 아닌 것:"
$posts | Where-Object { -not "$($_.title)".StartsWith('e2e ') } | Sort-Object postId |
  ForEach-Object { "  {0} | {1} | {2} | {3} | {4}~{5}" -f $_.postId, $_.status, $_.userName, $_.title, $_.startDate, $_.endDate }

$svcs = @(Get-Api '/services')
$e2eS = @($svcs | Where-Object { "$($_.title)".StartsWith('e2e ') })
"== 서비스 $($svcs.Count)개 (e2e $($e2eS.Count)) — e2e 아닌 것:"
$svcs | Where-Object { -not "$($_.title)".StartsWith('e2e ') } | Sort-Object serviceId |
  ForEach-Object { "  {0} | {1} | {2}" -f $_.serviceId, $_.hostName, $_.title }

foreach ($p in '/notifications', '/chatrooms', '/reservations/me', '/reservations/host/me') {
  $d = Get-Api $p
  if ($d -is [string]) { "== $p : $d" } else { "== $p : $(@($d).Count)건" }
}
