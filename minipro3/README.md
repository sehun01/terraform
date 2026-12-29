# Mini Project 3 · Terraform CI/CD Pipeline

## 1. 프로젝트 개요

서울 리전에서 GitHub `main`에 올린 Nginx 웹 페이지를 ECS Fargate에 배포합니다. 최종 접속 주소는 `terraform output -raw web_url`로 확인합니다. Windows에서 VS Code와 PowerShell 7을 사용하는 실습입니다.

> **비용 주의** · 실제 `terraform apply`부터 ALB, Fargate, EC2, 퍼블릭 IPv4, 스토리지, 빌드 등에서 요금이 발생할 수 있습니다. NAT Gateway는 만들지 않습니다. 실습을 마치면 [15절](#15-aws-리소스-삭제-방법)을 따라 정리하세요. HTTP 공개 데모이므로 개인정보나 비밀번호를 입력받는 용도로 사용하지 마세요.

## 2. 프로젝트 목적

콘솔에서 직접 만들던 네트워크, 권한, 실행 환경과 배포 단계를 Terraform 코드로 관리합니다. 첫 이미지가 없는 ECR을 자동으로 준비하고, 이후에는 코드 변경만으로 배포하는 과정을 실습합니다. CI 검증 실패와 배포 후 상태 검사 실패가 각각 어떻게 처리되는지도 확인합니다.

## 3. 사용 기술

| 구분 | 구성 |
|---|---|
| 로컬 | Windows, VS Code, PowerShell 7, Git, OpenSSH, Docker Desktop, AWS CLI v2 |
| IaC | Terraform 1.9 이상 2.0 미만, AWS Provider 6.x (잠금 파일 6.75.0) |
| 네트워크 | VPC, Internet Gateway, 2개 퍼블릭 서브넷, ALB |
| 테스트 및 빌드 | Amazon Linux 2023 EC2, CodeBuild, Docker, Nginx Alpine |
| 저장 및 배포 | GitHub, CodeConnections, CodePipeline, S3, ECR, ECS Fargate |
| 권한 및 관찰 | IAM, CloudWatch Logs, ALB 대상 상태 검사 |

## 4. 전체 아키텍처 구성도

```mermaid
flowchart TB
  Dev[개발자] -->|main Push| GH[GitHub]
  GH --> Conn[AWS CodeConnections]
  subgraph Pipeline[CodePipeline · myPipeline]
    Src[Source] --> CI[Build · mybuild] --> CD[Deploy · ECS]
  end
  Conn --> Src
  Src -->|소스 ZIP| S3[(비공개 S3)]
  CI -->|imagedefinitions.json| S3
  CI -->|HTTP 검사 후 Push| ECR[(ECR · myrepo)]
  PC[로컬 초기 빌드] -->|최초 bootstrap| ECR
  subgraph VPC["VPC 10.0.0.0/16 · 서울"]
    IGW[Internet Gateway]
    ALB[ALB · HTTP 80]
    ECS["ECS Fargate · myweb-svc"]
    EC2[EC2 · Docker 실습]
    IGW --> ALB -->|대상 그룹 IP · 80| ECS
  end
  Browser[브라우저] --> IGW
  Dev -->|지정 IP에서 SSH| EC2
  CD -->|새 태스크 정의| ECS
  ECR -->|Pull| ECS
  ECR -.->|테스트용 Pull| EC2
  ECS --> Logs[CloudWatch Logs]
  CI --> Logs
```

ALB와 ECS가 `ap-northeast-2a`의 `10.0.1.0/24` 및 `ap-northeast-2c`의 `10.0.2.0/24`를 사용합니다. 두 서브넷 모두 `0.0.0.0/0` 경로를 인터넷 게이트웨이에 연결합니다. 태스크는 퍼블릭 IP로 ECR과 로그 서비스에 접근합니다. 인바운드 HTTP는 ALB 보안 그룹에서만 허용합니다. 기본 태스크는 **1개**이므로 두 영역에 동시에 상시 실행되지는 않습니다.

## 5. Terraform Module 구성도

```mermaid
flowchart LR
  N[net] --> A[alb]
  N --> VM[ec2]
  N --> E[ecs]
  A -->|대상 그룹과 보안 그룹| E
  R[ecr] --> B[terraform_data.bootstrap] --> E
  R --> I[iam]
  R --> C[ci]
  S[cd 내부 S3 및 연결] -->|ARN| I
  I --> VM
  I --> E
  I --> C
  I --> P[cd 내부 파이프라인]
  S --> P
  E --> P
  C --> P
```

루트에서 8개 모듈을 호출합니다. `cd` 내부의 S3와 Connection은 역할 없이 먼저 생성됩니다. `iam`은 이 두 ARN과 이름으로 계산한 CodeBuild 및 ECS ARN을 사용합니다. 준비된 역할을 최종 파이프라인에 전달하므로 리소스 의존성이 순환하지 않습니다. 모듈 전체에 `depends_on`을 추가하면 이 순서가 깨질 수 있습니다.

## 6. 디렉터리 구조

```text
minipro3/
├── main.tf                    # Provider, 모듈 연결, 초기 이미지
├── variables.tf
├── output.tf
├── terraform.tfvars.example
├── modules/                   # 각 폴더에 main.tf, variables.tf, output.tf
│   ├── net/
│   ├── iam/
│   ├── ec2/
│   ├── ecr/
│   ├── alb/
│   ├── ecs/
│   ├── ci/
│   └── cd/
├── app/
│   ├── Dockerfile
│   ├── .dockerignore
│   ├── nginx.conf
│   └── index.html
├── scripts/check-image.sh     # ECR 검사 결과 검증
├── scripts/bootstrap.sh       # Linux 최초 이미지 준비
├── scripts/bootstrap.ps1
├── tests/
│   ├── check-image.sh
│   ├── infra.tftest.hcl
│   └── public-key.fixture     # 테스트 전용 문자열
├── buildspec.yml
├── .terraform.lock.hcl
├── .gitattributes
├── .gitignore
└── README.md
```

## 7. 모듈별 역할 및 설명

| 모듈 | 주요 작업 | 주요 출력 |
|---|---|---|
| net | VPC, 인터넷 게이트웨이, 서브넷과 공용 라우팅 테이블 연결 | VPC ID, 서브넷 ID 목록 |
| iam | EC2, ECS 실행, 빌드, 배포 역할별 정책과 인스턴스 프로파일 생성 | 역할 4개 ARN 및 프로파일 이름 |
| ec2 | SSM 공개 AMI로 테스트 서버 생성, Docker·Git 설치, IMDSv2 사용 | 퍼블릭 IP |
| ecr | `myrepo`, Push 스캔, 태그 없는 이미지 7일 후 삭제 | URL, ARN |
| alb | HTTP 리스너, IP 대상 그룹, `/` 응답 코드 200 검사 | DNS, 대상 그룹 ARN, 보안 그룹 ID |
| ecs | `mycluster`, `mytask`, `myweb-svc`, 로그 및 배포 실패 롤백 | 클러스터와 서비스 이름 |
| ci | `mybuild`에서 Docker 빌드 및 HTTP 검사, CloudWatch 로그 | 빌드 이름, ARN |
| cd | S3 퍼블릭 접근 차단 및 암호화, GitHub 연결, `myPipeline` 3단계 | 버킷 정보, 연결 ARN, 파이프라인 이름 |

EC2는 ECR 읽기, ECS 실행 역할은 이미지 다운로드와 로그 쓰기, CodeBuild는 빌드 산출물과 이미지 업로드, CodePipeline은 해당 연결·빌드·서비스 배포 권한을 가집니다. `iam:PassRole`은 ECS 실행 역할에 한정합니다. API 특성상 저장소나 태스크 정의로 제한할 수 없는 인증 토큰 발급과 태스크 정의 조회에만 전체 리소스 범위를 사용합니다. [ECS 권한 참조](https://docs.aws.amazon.com/service-authorization/latest/reference/list_ecs.html)와 [ECS 배포 액션](https://docs.aws.amazon.com/codepipeline/latest/userguide/action-reference-ECS.html)을 참고하세요.

## 8. 사전 설치 및 준비사항

1. Windows에 PowerShell 7(`pwsh`), Git, AWS CLI v2, Terraform, OpenSSH와 Docker Desktop을 설치합니다. Docker Desktop을 시작하고 Linux 컨테이너 모드로 둡니다.
2. VS Code에서 이 저장소를 열고 PowerShell 7 터미널을 사용합니다. 기존 GitHub 원격 저장소의 `main` 브랜치와 연결할 GitHub 계정을 준비합니다. GitHub App을 승인할 권한도 필요합니다.
3. 실습용 AWS 계정에서 같은 이름의 기존 수동 리소스가 있는지 확인합니다. 충돌하면 `terraform.tfvars`에서 `repository_name`, `cluster_name`, `task_family`, `service_name`, `build_name`, `pipeline_name` 등을 바꾸세요. `project`만 바꾸면 고정 기본 이름은 유지됩니다. 기존 리소스를 자동으로 가져오지 않습니다.

```powershell
Set-Location .\minipro3
pwsh -Version
terraform version
aws --version
docker version
git branch --show-current
git remote -v
Test-Path "$HOME/.ssh/id_ed25519.pub"
```

`docker version`에 Server까지 표시되어야 합니다. 기존 RSA 또는 ED25519 공개키를 사용하세요. 키가 없다면 아래처럼 새 파일명으로 생성하고 기존 파일을 덮어쓰지 마세요.

```powershell
ssh-keygen -t ed25519 -f "$HOME/.ssh/minipro3"
```

이 경우 공개키 경로는 `~/.ssh/minipro3.pub`입니다. 개인키는 로컬에만 보관합니다.

## 9. AWS CLI 인증 방법

조직의 IAM Identity Center를 쓰는 예시입니다. 기존 프로파일이 설정되어 있으면 해당 이름을 사용하고 최초 설정은 생략합니다.

```powershell
aws configure sso --profile lab
aws sso login --profile lab
$env:AWS_PROFILE = "lab"
$env:AWS_REGION = "ap-northeast-2"
aws sts get-caller-identity
```

같은 터미널에서 계정 ID와 역할을 확인한 후 Terraform을 실행합니다. SSO를 쓸 수 없으면 허가받은 CLI 프로파일을 선택하세요. Terraform과 초기 빌드 스크립트가 같은 프로파일을 사용해야 합니다. 코드, Git, `tfvars`에 액세스 키를 넣지 마세요.

실행자에게는 해당 인프라 관리, IAM 역할 전달, SSM 공개 AMI 조회, Connection 사용 및 전달, ECR 목록 조회·로그인·Push 권한이 필요합니다. 계정에서 ALB와 ECS를 처음 사용하면 서비스 연결 역할 생성 권한도 필요할 수 있습니다. 이 권한과 프로젝트 안에서 만드는 서비스 역할은 별개입니다.

## 10. Terraform 실행 순서

### Linux에서 실행하거나 중단된 구축 재개하기

Terraform을 실행하는 Linux 호스트에는 Bash, AWS CLI v2, curl과 Docker가 필요합니다. Docker 데몬에 연결할 수 없으면 설치된 Podman을 사용합니다. PowerShell 설치는 필요 없습니다. Windows에서 VS Code로 원격 접속하는 경우에도 실제 터미널이 Linux라면 이 경로가 적용됩니다.

```bash
# 기존 minipro3 폴더에서 실행합니다.
docker info || podman info
aws sts get-caller-identity
terraform plan
terraform apply
```

이미 구축을 시작했다면 기존 상태 파일과 변수 파일을 유지하세요. 최초 이미지 준비에 실패한 경우 계획에서 `terraform_data.bootstrap` 교체와 나머지 생성을 확인합니다. 예상하지 않은 AWS 리소스 삭제나 교체가 있으면 적용 전에 확인하세요.

### 10.1 사용자 설정

`minipro3` 폴더에서 한 번만 복사하고 VS Code에서 수정합니다.

```powershell
if (-not (Test-Path .\terraform.tfvars)) {
    Copy-Item .\terraform.tfvars.example .\terraform.tfvars
}
code .\terraform.tfvars
```

| 변수 | 입력 기준 |
|---|---|
| `github_repository` | 필수. 실제 `소유자/저장소`를 대소문자까지 맞춰 입력합니다. `https://`와 `.git`은 제외합니다. |
| `ssh_cidr` | 필수. 현재 인터넷 접속 공인 IPv4에 `/32`를 붙입니다. 예시 IP는 문서용입니다. |
| `public_key_path` | 필수 확인. 실제 공개키 파일을 `~/.ssh/id_ed25519.pub` 또는 `C:/Users/사용자/.ssh/minipro3.pub`처럼 지정합니다. |
| `source_dir` | GitHub에 `minipro3/buildspec.yml`이 있으면 `"minipro3"`, 저장소 최상단에 `buildspec.yml`이 있으면 `""`입니다. |
| `connection_arn` | 신규 연결은 `null`, 기존 연결은 서울 리전의 사용 가능한 GitHub Connection ARN을 입력합니다. |
| `github_branch`, `instance_type`, `desired_count` | 기본값은 `main`, `t3.micro`, `1`입니다. 서버는 x86_64 인스턴스를 선택합니다. |
| `allow_cleanup` | 기본 `false`를 유지합니다. 실습 종료 시 [15절](#15-aws-리소스-삭제-방법)을 먼저 확인합니다. |

### 기존 배포에 보안 변경 반영하기

이미 이 프로젝트를 사용 중이면 **먼저 Terraform을 적용한 뒤 변경 코드를 Push**합니다. CodeBuild가 새 검사를 실행하려면 해당 저장소의 `ecr:DescribeImageScanFindings` 권한이 필요합니다. 작업 중인 파이프라인은 먼저 완료되도록 기다리세요.

1. `minipro3`에서 `terraform init`, `terraform validate`, `terraform test`를 실행합니다. Bash에서는 `bash tests/check-image.sh`로 외부 요청 없이 검사 로직을 확인할 수 있습니다.
2. `terraform plan`으로 ECR 태그 덮어쓰기 방지, CodeBuild 검사 권한, ALB 잘못된 헤더 제거를 확인합니다. 예상하지 않은 삭제나 교체가 없으면 `terraform apply`를 실행합니다.
3. Git에서 이미 추적 중이던 상태 파일은 무시 규칙만으로 제외되지 않습니다. 로컬 파일을 보존하려면 `git rm --cached -- 파일경로`로 추적 해제한 다음 변경 내역을 검토하고 커밋에 포함합니다. 이 작업은 과거 Git 기록을 지우지 않습니다. 공개된 이력에 자격 증명이 있었다면 즉시 폐기·교체하고 [GitHub의 민감 정보 제거 절차](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository)를 따르세요.
4. 저장소 루트에서 `git add -- minipro3` 후 `git diff --cached --name-status`를 확인합니다. 의도한 변경만 커밋하고 Push합니다. 기존 상태 파일의 추적 해제를 함께 반영할 때는 커밋 명령에 특정 폴더만 지정하지 마세요.
5. CodePipeline에서 새 커밋이 성공했는지 확인합니다. 실패 시 이전 서비스가 유지되므로 ECR과 CodeBuild 로그를 함께 확인하세요. Terraform을 적용하는 것만으로 현재 컨테이너가 교체되지는 않습니다.

**선택 설정** · `terraform.tfvars.example`의 주석 예시를 참고하세요.

- `https`는 ALB로 연결되는 도메인과 동일 리전의 발급 완료된 ACM 인증서가 모두 필요합니다. 설정하면 443 포트를 열고 HTTP 요청을 지정한 도메인의 HTTPS로 리디렉션합니다. DNS와 인증서는 별도로 관리합니다. 설정 전에는 공개 HTTP만 제공하므로 민감한 데이터를 보내지 마세요.
- `alarm_topic_arn`에 기존 SNS 표준 주제 ARN을 입력하면 정상 대상 없음, 대상 5xx, ALB 5xx를 각각 1분 간격으로 감시합니다. 2회 연속 이상 및 복구 시 알림을 발행합니다. SNS가 CloudWatch 발행을 허용하는지, 알림 구독이 승인됐는지 확인하세요. 지표 누락은 장애로 간주하지 않습니다. 경보와 SNS 비용이 발생할 수 있습니다.
- 두 옵션의 기본값은 `null`입니다. 태스크 수는 기본 1개이며 다중 가용 영역 운영 시 비용을 검토하고 2개 이상으로 조정합니다.
- GitHub에서 `main` 보호 규칙을 설정하고 특히 Dockerfile, 빌드 명령, 검사 스크립트 변경에 대한 검토를 권장합니다. 자동 배포는 해당 브랜치에 쓰기 권한이 있는 사용자를 신뢰합니다.

### 10.2 로컬 검증과 소스 준비

```powershell
terraform fmt -recursive
terraform init
terraform validate
terraform test
git status --short
git add -- .
git diff --cached --stat
```

현재 브랜치가 `main`이고 원격 `origin`이 대상 GitHub 저장소인지 확인합니다. 커밋 대상에 다른 작업, 개인키, 상태 파일, `terraform.tfvars`가 없는지 확인하세요. 잠금 파일 `.terraform.lock.hcl`은 재현성을 위해 포함합니다. 이 저장소와 같은 구조라면 현재 폴더의 파일만 커밋합니다. 원격에 코드가 있다면 첫 커밋은 생략합니다.

```powershell
git commit -m "Add Mini Project 3 infrastructure and web app" -- .
git push origin main
```

CodePipeline V1의 GitHub 소스 액션은 `DetectChanges = "true"`로 `github_branch`(기본 `main`)의 변경을 감지합니다. 적용 후 새 커밋을 Push하고 릴리스 버튼을 누르지 않은 상태에서 실행 기록의 커밋 ID를 확인하세요. 소스 ZIP에는 저장소 전체가 포함됩니다. 다른 폴더에 민감한 파일이 커밋되어 있으면 전용 비공개 저장소를 사용하세요. `main` 브랜치를 보호하고 신뢰하는 변경만 병합하세요. 빌드 단계에서 소스의 명령을 Docker 권한으로 실행합니다.

### 10.3 계정 확인과 최초 구축

```powershell
aws sts get-caller-identity
terraform plan
terraform apply
terraform output
Start-Process (terraform output -raw web_url)
```

`plan`과 `apply`에 표시되는 대상 및 비용 발생 가능성을 검토하고 진행할 때만 `yes`를 입력합니다. `apply` 시 아래 순서로 초기 이미지를 준비합니다.

1. ECR을 만들고 `terraform_data.bootstrap`이 실행 환경에 따라 Windows에서는 PowerShell 7, Linux에서는 Bash를 실행합니다.
2. 초기 빌드 스크립트가 `bootstrap` 태그를 조회합니다. 있으면 ECR 검사를 다시 확인한 뒤 재사용하고, 없으면 현재 로컬 `app`을 `linux/amd64` 이미지로 빌드합니다.
3. 로컬 임시 포트에서 HTTP 200과 `Deployment Success` 문구를 확인하고 ECR에 Push합니다. 초기 빌드 실행자도 검사 조회 권한이 필요합니다. 검사에 실패하면 ECS 서비스 생성 전 중단됩니다. 다른 인프라는 이미 생성되었을 수 있으므로 원인 해결 후 같은 상태에서 다시 실행하거나 정리합니다.
4. ECS가 `myrepo:bootstrap`으로 먼저 시작합니다. ALB에서 정상화된 후 파이프라인을 만듭니다. 앱 수정은 이 스크립트를 다시 실행하지 않습니다.

로컬 상태 파일은 이 프로젝트를 관리하고 삭제하는 데 필요합니다. 별도의 안전한 위치에 보호하고 Git에는 올리지 마세요. `terraform test`는 AWS 모의 Provider와 `plan`만 사용하며 실제 배포를 대신 검증하지는 않습니다.

## 11. GitHub 연동 방법

**기존 연결**은 서울 리전의 Developer Tools 설정에서 `AVAILABLE` 상태와 대상 저장소 접근 권한을 확인한 뒤, **첫 apply 전** `connection_arn`에 ARN을 입력합니다. 이 연결은 프로젝트 삭제 시 유지됩니다.

**신규 연결**은 `connection_arn = null`로 두고 다음과 같이 한 번 승인합니다.

1. `terraform output -raw connection_arn`으로 새 연결을 확인합니다.
2. AWS 콘솔의 서울 리전에서 Developer Tools → Settings → Connections로 이동합니다.
3. `minipro3-github`의 보류 중인 연결을 선택하고 **Update pending connection**을 누릅니다.
4. GitHub 계정으로 로그인하고 GitHub App을 설치하거나 기존 설치를 선택합니다. 해당 저장소 접근을 허용한 뒤 연결을 완료합니다.
5. `AVAILABLE`을 확인합니다. 승인 전 첫 Source 실행이 실패했다면 아래 명령으로 한 번 실행하거나 다음 Push를 사용합니다.

```powershell
aws codepipeline start-pipeline-execution --name (terraform output -raw pipeline_name)
```

생성한 연결은 승인 후에도 `connection_arn = null`을 유지합니다. 같은 ARN을 변수에 복사하면 Terraform이 관리하던 연결의 삭제를 계획할 수 있습니다. 이후 Push 감지는 [AWS CodeConnections 소스 액션](https://docs.aws.amazon.com/codepipeline/latest/userguide/action-reference-CodestarConnectionSource.html)이 담당합니다. [최초 연결 승인 안내](https://docs.aws.amazon.com/dtconsole/latest/userguide/connections-update.html)도 참고하세요.

## 12. CI/CD 동작 과정

1. **Source**가 GitHub `main`의 소스 ZIP과 커밋 정보를 전달합니다.
2. **Build**가 `buildspec.yml`에서 ECR에 로그인하고 태그를 `커밋SHA-빌드번호`로 만듭니다. 태그 덮어쓰기가 금지되어 같은 커밋을 다시 빌드해도 새 태그가 필요합니다. 베이스 이미지는 digest로 고정하고 빌드마다 Alpine 패키지를 갱신합니다. CI에서 읽기 전용 파일시스템과 쓰기 가능한 임시 경로로 실행한 뒤 UID 101, HTTP 200, 성공 문구와 원본 HTML 일치를 확인합니다. ECS의 루트 파일시스템은 여전히 쓰기 가능하며 Nginx는 비루트 사용자로 실행됩니다.
3. Push한 뒤 [ECR 기본 스캔](https://docs.aws.amazon.com/AmazonECR/latest/userguide/image-scanning-basic.html) 완료를 기다립니다. CRITICAL 또는 HIGH가 있거나 검사 실패·시간 초과 시 중단합니다. 통과하면 `imagedefinitions.json`에 `myweb`과 검사한 이미지의 `저장소URL@sha256:…`를 기록합니다. 이 파일만 다음 단계로 전달합니다. 명령이 실패하면 Build가 실패하고 Deploy는 실행되지 않습니다.
4. **Deploy**가 현재 서비스의 태스크 정의를 바탕으로 새 리비전을 등록합니다. 기본 설정은 Fargate, `awsvpc`, CPU 256, 메모리 512 MiB, 포트 80입니다. 새 태스크가 정상화되는 동안 이전 태스크도 실행될 수 있습니다.
5. ALB의 `/` 검사 실패 등으로 배포가 실패하면 ECS 배포 회로 차단기가 직전 성공 배포로 복구를 시도합니다. 최초 배포에는 이전 성공 버전이 없습니다. [AWS ECS 롤백 동작](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/deployment-circuit-breaker.html)을 참고하세요.

**변경 관리** · Terraform은 서비스의 `task_definition` 변경만 무시합니다. 이후 `terraform apply`로 태스크 수를 조정해도 CD 리비전을 초기 이미지로 되돌리지 않습니다. CPU, 메모리, 실행 역할 등 태스크 정의 자체를 수정할 때는 새 리비전에 현재 운영 이미지 URI를 반영한 뒤 별도로 서비스를 업데이트해야 합니다. 서비스 자체를 교체하면 초기 이미지로 시작하므로 파이프라인 재배포를 확인하세요.

## 13. 자동 배포 테스트 방법

아래 예시는 초기 화면이 `Version 1.0`인 경우입니다. 이미 버전을 변경했다면 현재 표시된 문자열과 다음 버전으로 바꾸세요. PowerShell 7에서 아래 명령을 실행하면 UTF-8로 버전 문구만 바꿉니다. VS Code로 직접 수정해도 됩니다.

```powershell
$page = Get-Content .\app\index.html -Raw
$page.Replace('Version 1.0', 'Version 2.0') | Set-Content .\app\index.html -Encoding utf8NoBOM -NoNewline
git diff -- app/index.html
git add -- app/index.html
git commit -m "Release Version 2.0" -- app/index.html
git push origin main
git rev-parse HEAD
```

CodePipeline에서 새 실행의 Source, Build, Deploy가 모두 성공할 때까지 확인합니다. ECR 태그가 위 Git 커밋 ID로 시작하고 해당 이미지의 digest가 새 태스크 정의와 일치하며 페이지에 `Version 2.0`이 나타나면 성공입니다. 앱 변경에 Terraform 재실행은 필요 없습니다.

```powershell
aws codepipeline get-pipeline-state --name (terraform output -raw pipeline_name) --query 'stageStates[].[stageName,latestExecution.status]' --output table
$task = aws ecs describe-services --cluster (terraform output -raw ecs_cluster) --services (terraform output -raw ecs_service) --query 'services[0].taskDefinition' --output text
aws ecs describe-task-definition --task-definition $task --query 'taskDefinition.containerDefinitions[0].image' --output text
(Invoke-WebRequest (terraform output -raw web_url)).Content | Select-String 'Version 2.0' -SimpleMatch -Quiet
```

### 선택 실습 · EC2에서 초기 이미지 직접 실행

PowerShell에서 `terraform output -raw ecr_url` 결과를 복사한 후 접속합니다. 지정한 공개키와 짝이 맞는 개인키 경로를 사용합니다.

```powershell
terraform output -raw ecr_url
ssh -i "$HOME/.ssh/id_ed25519" "ec2-user@$(terraform output -raw ec2_public_ip)"
```

접속한 EC2의 **Bash**에서 실행합니다. 초기 설치 중이었다면 `cloud-init status --wait` 완료 후 다시 로그인해 Docker 그룹을 적용합니다.

```bash
cloud-init status --wait
read -rp "ECR URL: " REPO
aws ecr get-login-password --region ap-northeast-2 | docker login --username AWS --password-stdin "${REPO%%/*}"
docker run -d --name web-test -p 127.0.0.1:8080:80 "$REPO:bootstrap"
curl -fsS --retry 5 --retry-connrefused http://127.0.0.1:8080/
docker rm -f web-test
exit
```

EC2에는 초기 태그를 사용하므로 최신 ALB 화면과 버전이 다를 수 있습니다. 최신 이미지는 `bootstrap`을 ECR에 표시된 전체 태그(커밋 SHA와 빌드 번호)로 바꿔 실행합니다.

## 14. 트러블슈팅

| 증상 | 확인 및 조치 |
|---|---|
| `terraform init`에서 Provider 다운로드 실패 | Registry 접속과 프록시 설정을 확인하고 잠금 파일을 유지한 채 재시도합니다. |
| 자격 증명 만료, `AccessDenied` | 같은 터미널에서 `aws sts get-caller-identity`를 확인하고 SSO를 갱신합니다. 실패한 API와 실행 역할을 구분해 필요한 권한만 확인합니다. |
| `pwsh` 또는 Docker 연결 오류 | PowerShell 7의 PATH, Docker Desktop의 Linux 엔진, `docker version`의 Server 정보와 공개 Nginx 이미지 다운로드 가능 여부를 확인합니다. |
| 초기 이미지 수동 삭제 | 같은 계정에서 `terraform plan -replace=terraform_data.bootstrap`을 확인한 뒤 `terraform apply -replace=terraform_data.bootstrap`으로 초기 태그를 다시 준비합니다. |
| Source 실패 또는 감지 안 됨 | Connection의 `AVAILABLE` 상태, GitHub App 설치 범위, 소유자와 저장소 대소문자, 브랜치를 확인합니다. |
| `YAML_FILE_ERROR` 또는 Dockerfile 누락 | GitHub 실제 경로와 `source_dir`를 비교합니다. `buildspec.yml`과 `app`은 같은 상위 폴더에 있어야 합니다. |
| ECR 검사 차단 | 검사한 태그의 결과와 패치 버전을 확인하세요. 베이스 digest 또는 패키지를 갱신하고 다시 빌드합니다. 기존 `bootstrap` 태그 자체가 차단됐다면 사용 중인 서비스와 백업을 확인한 뒤 깨끗한 초기 이미지를 준비해야 합니다. 기존 태그는 자동으로 덮어쓰지 않습니다. |
| Build 실패 | CloudWatch의 `/aws/codebuild/mybuild`에서 최초 실패 명령을 찾습니다. 기본 페이지에 `Deployment Success` 문구가 있어야 합니다. |
| Deploy 실패, ALB 503 또는 502 | ECS 서비스 이벤트, 중지된 태스크 사유, `/ecs/mytask` 로그, 대상 그룹 상태, 포트 80 및 ALB 보안 그룹 참조를 확인합니다. |
| SSH 시간 초과 | 현재 공인 IP의 `/32`가 맞는지, EC2 상태 검사와 사용자 이름 `ec2-user`를 확인합니다. IP가 바뀌면 `ssh_cidr`만 수정하고 plan 후 적용합니다. |
| AMI 업데이트 | 자동 교체를 막기 위해 AMI 변경을 무시합니다. 교체가 필요할 때 서버 데이터를 백업한 후 `terraform plan -replace=module.ec2.aws_instance.this`로 교체 범위를 확인합니다. |

기본 이름을 변경했다면 실제 로그 그룹 이름을 사용합니다.

```powershell
aws logs tail /aws/codebuild/mybuild --since 30m
aws logs tail /ecs/mytask --since 30m
aws ecs describe-services --cluster (terraform output -raw ecs_cluster) --services (terraform output -raw ecs_service) --query 'services[0].events[:5].message'
```

## 15. AWS 리소스 삭제 방법

**삭제 전에** 새 Push를 중단하고 진행 중인 파이프라인과 빌드가 종료되었는지 확인합니다. 계정, 리전, 저장소, 버킷을 확인하고 필요한 이미지는 `docker pull`과 `docker save`로, S3 산출물은 별도 안전한 경로로 백업합니다. 소스 ZIP이 포함되므로 프로젝트 폴더에 백업하지 마세요.

```powershell
aws sts get-caller-identity
terraform output
$bucket = terraform output -raw artifact_bucket
$repo = (terraform output -raw ecr_url).Split('/', 2)[1]
aws ecr list-images --repository-name $repo
aws s3 ls "s3://$bucket/" --recursive
```

기본값 `allow_cleanup = false`에서는 ECR과 S3가 비어 있지 않으면 해당 저장소 삭제가 실패합니다. 다른 인프라는 먼저 삭제될 수 있습니다. 태그가 있는 이미지는 자동 만료되지 않고, S3 산출물은 14일 후 만료됩니다. 보관이 필요한 데이터는 만료 전에 복사하세요.

### 직접 확인하며 정리하기

1. 백업을 확인하고 AWS 콘솔에서 **이 프로젝트의 ECR 저장소 내부 이미지**와 **산출물 버킷 내부 객체**만 비웁니다. 외부에서 버전 관리를 켰다면 이전 버전 및 삭제 마커도 확인합니다.
2. 아래 계획을 검토한 후 삭제합니다. 중간에 삭제가 실패하면 남은 데이터와 오류를 확인한 다음 같은 상태에서 다시 시도합니다.

```powershell
terraform plan -destroy
terraform destroy
```

### 폐기 가능한 실습 데이터까지 일괄 삭제하기

**복구가 필요 없는 경우에만** `terraform.tfvars`에서 `allow_cleanup = true`로 변경합니다. 이 설정은 이후 버킷이나 저장소가 교체될 때도 내부 데이터를 지울 수 있습니다. **먼저 apply로 삭제 옵션을 상태에 기록**하고, 다른 변경이 없는지 확인한 뒤 진행합니다.

```powershell
terraform plan
terraform apply
terraform plan -destroy
terraform destroy
```

정리 후 `allow_cleanup`을 다시 `false`로 돌려놓습니다. `terraform state list`와 콘솔에서 잔여 리소스를 확인합니다. GitHub App 설치, 외부에서 가져온 기존 Connection, CodePipeline이 추가한 ECS 태스크 정의 리비전은 Terraform이 관리하지 않습니다. 필요하면 다른 서비스 사용 여부를 확인한 뒤 별도로 정리하세요. 새로 생성한 Connection은 Terraform이 삭제합니다. 삭제가 끝나기 전에 상태 파일을 지우지 마세요.

## 16. 발표 및 시연 순서

1. 수동 구축 경험을 소개하고 4절의 아키텍처에서 GitHub부터 ALB까지 요청과 배포 경로를 짚습니다.
2. `main.tf`와 모듈 구성도에서 CI와 CD의 분리, 네트워크와 서비스별 권한을 설명합니다.
3. `terraform validate`와 `terraform test` 결과를 보여주고, ECR의 `bootstrap` 태그와 ALB의 현재 버전을 확인합니다.
4. `app/index.html`을 `Version 2.0`으로 바꿔 Push합니다. CodeBuild 로그에서 HTTP 검사와 이미지 Push 순서를 확인합니다.
5. Git 커밋과 ECR 태그를 비교하고 ECS 새 리비전, ALB 정상 대상, `Version 2.0` 화면을 보여줍니다.
6. `terraform plan`으로 이미지가 되돌아가지 않는지 확인합니다. 빌드 실패 시 배포 차단과 ECS 롤백의 차이, 데이터 보존과 실습 종료 절차를 설명합니다.
