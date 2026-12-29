# Terraform이 ECR 생성 후, ECS 태스크 정의를 등록하기 전에 이 파일을 실행합니다.
#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$env:AWS_PAGER = ''

function Assert-CommandSuccess([string]$Step) {
    if ($LASTEXITCODE -ne 0) {
        throw "$Step failed (exit $LASTEXITCODE)"
    }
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
    exit 0
}

$app = Join-Path $PSScriptRoot '../app'
docker build --platform linux/amd64 -t $image $app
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
} finally {
    Remove-Item -LiteralPath $config.FullName -Recurse -Force
}
