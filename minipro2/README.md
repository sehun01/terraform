# minipro2 실습

미국 동부(오하이오) 리전의 us-east-2a, us-east-2c에 퍼블릭과 프라이빗 서브넷을 하나씩 생성합니다.
ALB → 대상 그룹 → 프라이빗 서브넷별 Amazon Linux 2023 EC2 한 대씩 → Aurora MySQL 클러스터 순으로 연결됩니다.
DB는 쓰기 1대와 읽기 1대로 구성하며 PHP는 쓰기 엔드포인트를 사용합니다.

## 실행

AWS 자격 증명, SSH 공개키 `~/.ssh/id_ed25519.pub`, Terraform 1.6 이상을 준비하고 프로젝트 루트에서 실행합니다.

```powershell
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan -out=lab.tfplan
terraform apply lab.tfplan
terraform output -raw url
```

웹 서버 초기화 후 URL을 여러 번 열어 호스트 이름과 Aurora MySQL 연결 결과를 확인합니다.
두 서버가 번갈아 표시되는 순서는 보장되지 않습니다. /health.html은 Apache만 확인합니다.
대상이 비정상이면 EC2의 /var/log/cloud-init-output.log에서 설치 오류를 확인합니다.

## 실습 시 주의점

- 기본 HTTP 접속은 전체 공개입니다. terraform.tfvars에 http_cidr = "203.0.113.10/32" 형식으로 본인의 공인 IP를 지정하는 것을 권장합니다.
- 실습용 PHP는 요청마다 AWS CLI로 Secrets Manager에서 관리자 자격 증명을 조회합니다. 운영 시에는 전용 최소 권한 DB 계정, 캐시, HTTPS를 적용하세요.
- NAT Gateway 한 대를 공유하므로 2a 장애 시 두 영역의 외부 통신에 영향이 있습니다.
- Terraform이 EC2 두 대를 직접 관리합니다. 장애 시 자동 교체되지 않으며 AMI나 사용자 데이터가 변경되면 적용 시 교체됩니다. 기존 ASG에서 전환하는 동안 접속이 일시 중단될 수 있습니다.
- ALB, NAT, EC2, Aurora, Secrets Manager 등에 비용이 발생합니다. 실습 후 terraform destroy로 정리하세요. 최종 DB 스냅샷은 생성하지 않습니다.
