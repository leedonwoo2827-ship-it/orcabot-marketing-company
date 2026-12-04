# 1인 마케팅회사 실습 저장소 만들기
# 사용법 (PowerShell):
#   powershell -ExecutionPolicy Bypass -File practice\setup-practice.ps1
#   powershell -ExecutionPolicy Bypass -File practice\setup-practice.ps1 -Target D:\orca-marketing-practice -Force
# 만드는 것:
#   00-창업      빈 회사. 세팅 강(L01~L02)의 자료만 들어 있다.
#   마케팅회사   회사 헌장·고객사 정보·표준 템플릿·팀 폴더가 갖춰진 회사(practice\base) + 봇 강(L03~)의 자료.
# 강별 자료는 lectures\LNN\assets\ 아래에 "저장소 기준 경로 그대로" 들어 있고, 그대로 복사된다.
# 저장소마다 .gitignore, .env.example(SITE_URL) 을 만들고 git init + 첫 커밋을 한다(Orca 워크트리는 git 저장소에서 동작한다).

param(
    [string]$Target = "D:\orca-marketing-practice",
    [string]$SiteUrl = "https://axexam.mycafe24.com/exam/",
    [switch]$Force
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
$Lectures = Join-Path $Root "lectures"
$Base = Join-Path $PSScriptRoot "base"

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host "git 이 없습니다. Git for Windows 를 먼저 설치하세요: https://git-scm.com/download/win" -ForegroundColor Red
    exit 1
}

$Teams = @("00_본부", "01_전략리서치", "02_카피콘텐츠", "03_크리에이티브", "04_배포채널", "05_CRM리드", "06_데이터총괄", "승인대기", "발행예정")

# 저장소 = 강 번호 목록 (curriculum.md 와 같게 유지)
$Repos = [ordered]@{
    "00-창업"   = @{ Lectures = 1..2;  WithBase = $false }
    "마케팅회사" = @{ Lectures = 3..60; WithBase = $true }
}

function Invoke-Git([string]$Dir, [string[]]$GitArgs) {
    & git -C $Dir -c user.name="orca-practice" -c user.email="practice@example.invalid" -c core.autocrlf=false -c core.safecrlf=false -c core.quotepath=false @GitArgs | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "git $($GitArgs -join ' ') 실패: $Dir" }
}

function Copy-Tree([string]$Src, [string]$Dest) {
    if (-not (Test-Path -LiteralPath $Src)) { return }
    Get-ChildItem -LiteralPath $Src -Force | ForEach-Object {
        $to = Join-Path $Dest $_.Name
        if ($_.PSIsContainer) {
            New-Item -ItemType Directory -Force -Path $to | Out-Null
            Copy-Tree $_.FullName $to
        } else {
            if (Test-Path -LiteralPath $to) { Write-Host "  [주의] 이름 겹침, 덮어씀: $($_.Name)" -ForegroundColor Yellow }
            Copy-Item -LiteralPath $_.FullName -Destination $to -Force
        }
    }
}

New-Item -ItemType Directory -Force -Path $Target | Out-Null

function Write-NoBom([string]$Path, [string[]]$Lines, [switch]$Raw) {
    # PowerShell 5.1 의 Set-Content -Encoding UTF8 은 BOM 을 붙인다 → .env 첫 줄 키가 깨져 봇이 SITE_URL 을 못 읽는다.
    $text = if ($Raw) { $Lines -join '' } else { ($Lines -join "`r`n") + "`r`n" }
    [IO.File]::WriteAllText($Path, $text, (New-Object Text.UTF8Encoding $false))
}

foreach ($name in $Repos.Keys) {
    $cfg = $Repos[$name]
    $repo = Join-Path $Target $name
    $saved = $null
    if (Test-Path $repo) {
        if (-not $Force) { Write-Host "[건너뜀] $repo 가 이미 있습니다. 다시 만들려면 -Force" -ForegroundColor Yellow; continue }
        $keep = Join-Path $repo ".env"
        if (Test-Path $keep) { $saved = Get-Content -Raw -LiteralPath $keep }
        Remove-Item -Recurse -Force $repo
    }
    New-Item -ItemType Directory -Force -Path $repo | Out-Null

    if ($cfg.WithBase) {
        Copy-Tree $Base $repo
        foreach ($t in $Teams) {
            $d = Join-Path $repo $t
            New-Item -ItemType Directory -Force -Path $d | Out-Null
            if (-not (Get-ChildItem -LiteralPath $d -Force)) { Set-Content -Path (Join-Path $d ".gitkeep") -Value "" }
        }
    }
    foreach ($n in $cfg.Lectures) {
        Copy-Tree (Join-Path $Lectures ("L{0:D2}\assets" -f $n)) $repo
    }

    Write-NoBom (Join-Path $repo ".gitignore") @("# .env 는 고객사 사이트 주소(SITE_URL)만 담아 커밋한다: 워크트리에도 따라가야 봇이 읽는다. 비밀 값은 .env.local 에.", ".env.local", "*.key", "__pycache__/", ".venv/")
    Write-NoBom (Join-Path $repo ".env.example") @(
        "# 이 파일을 복사해 .env 로 이름을 바꿔 쓰세요. 고객사 사이트 주소가 바뀌면 여기만 고칩니다.",
        "SITE_URL=$SiteUrl"
    )
    if ($saved) { Write-NoBom (Join-Path $repo ".env") @($saved.TrimStart([char]0xFEFF)) -Raw }
    else { [IO.File]::WriteAllText((Join-Path $repo ".env"), "SITE_URL=$SiteUrl`r`n", (New-Object Text.UTF8Encoding $false)) }

    $readme = Join-Path $repo "README.md"
    if (-not (Test-Path $readme)) {
        Write-NoBom $readme @(
            "# 실습 저장소: $name",
            "",
            "「오르카봇으로 1인 마케팅회사 만들기」 실습 파일입니다.",
            "고객사 XAMpass의 공개 정보 외에, 광고 성과·댓글·고객·매출 자료는 모두 가상입니다(파일 이름이 _가상 으로 끝납니다).",
            "Orca 에서 이 폴더를 프로젝트로 추가해 실습하세요."
        )
    }

    Invoke-Git $repo @("init", "-b", "main")
    Invoke-Git $repo @("add", ".")
    Invoke-Git $repo @("commit", "-m", "실습 파일 준비")
    Write-Host "[완료] $repo" -ForegroundColor Green
}

Write-Host ""
Write-Host "실습 환경 준비 끝: $Target" -ForegroundColor Cyan
