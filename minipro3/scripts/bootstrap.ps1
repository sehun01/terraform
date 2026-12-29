# Terraform이 ECR 생성 후, ECS 태스크 정의를 등록하기 전에 이 파일을 실행합니다.
#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$env:AWS_PAGER = ''

function Assert-CommandSuccess([string]$Step) {
    if ($LASTEXITCODE -ne 0) {
        throw "$Step failed (exit $LASTEXITCODE)"
    }
}

# 기존 초기 이미지도 동일하게 검사합니다.
function Confirm-ImageScan([string]$Repository) {
    for ($i = 0; $i -lt 36; $i++) {
        $result = aws ecr describe-image-scan-findings --repository-name $Repository --region $env:AWS_REGION --image-id imageTag=bootstrap --no-paginate --output json 2>&1
        if ($LASTEXITCODE -ne 0) {
            if ("$result" -notmatch 'ScanNotFoundException|ImageNotFoundException') { throw "$result" }
        } else {
            $scan = $result | ConvertFrom-Json
            $status = $scan.imageScanStatus.status
            if ($status -eq 'COMPLETE') {
                $counts = $scan.imageScanFindings.findingSeverityCounts
                if (!$scan.imageScanFindings.imageScanCompletedAt -or $counts.CRITICAL -or $counts.HIGH) {
                    throw 'ECR scan incomplete or HIGH/CRITICAL findings detected.'
                }
                return
            }
            if ($status -notin @('PENDING', 'IN_PROGRESS')) { throw "ECR scan failed ($status)" }
        }
        Start-Sleep -Seconds 5
    }
    throw 'ECR scan timed out.'
}

$image = $env:IMAGE_URI
$registry, $repoTag = $image -split '/', 2
$repo, $tag = $repoTag -split ':', 2
if (!$registry -or !$repo -or $tag -ne 'bootstrap' -or !$env:AWS_REGION) {
    throw 'Run this script through Terraform with IMAGE_URI and AWS_REGION.'
}
# 중단 후 재시도해도 같은 태그를 불필요하게 덮어쓰지 않습니다.
$existing = aws ecr list-images --repository-name $repo --region $env:AWS_REGION --query "imageIds[?imageTag=='bootstrap'].imageTag" --output text
Assert-CommandSuccess 'ECR list'
if ($existing -contains $tag) {
    Write-Host "Already uploaded $image"
    Confirm-ImageScan $repo
    exit 0
}

$app = Join-Path $PSScriptRoot '../app'
$env:BUILDX_NO_DEFAULT_ATTESTATIONS = '1'
docker build --no-cache --platform linux/amd64 -t $image $app
Assert-CommandSuccess 'Docker build'

# 로컬에서만 접근 가능한 임시 포트로 첫 이미지도 검증합니다.
$container = docker run -d -p 127.0.0.1::80 $image
Assert-CommandSuccess 'Docker run'
try {
    $binding = docker port $container 80/tcp
    Assert-CommandSuccess 'Docker port'
    $healthy = $false
    for ($i = 0; $i -lt 15; $i++) {
        try {
            $response = Invoke-WebRequest -Uri "http://$binding/" -TimeoutSec 3 -NoProxy
            $healthy = $response.StatusCode -eq 200 -and $response.Content.Contains('Deployment Success')
            if ($healthy) { break }
        } catch {
            # Nginx 시작을 기다린 후 다시 확인합니다.
        }
        Start-Sleep -Seconds 1
    }
    if (!$healthy) { throw 'Initial container HTTP test failed.' }
} finally {
    docker rm -f $container | Out-Null
}

# 기존 Docker 로그인 정보와 분리하고 임시 인증 파일을 작업 후 삭제합니다.
$config = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString()))
try {
    $password = aws ecr get-login-password --region $env:AWS_REGION
    Assert-CommandSuccess 'ECR password'
    $password | docker --config $config.FullName login --username AWS --password-stdin $registry
    Assert-CommandSuccess 'ECR login'
    docker --config $config.FullName push $image
    Assert-CommandSuccess 'ECR push'
    Confirm-ImageScan $repo
} finally {
    Remove-Item -LiteralPath $config.FullName -Recurse -Force
}
