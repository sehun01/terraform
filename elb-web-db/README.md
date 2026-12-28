# ALB, EC2 두 대와 RDS MySQL

Terraform 1.10 이상과 AWS 자격 증명이 필요합니다. us-east-2의 기본 VPC와 서로 다른 가용 영역에 있는 기본 퍼블릭 서브넷 두 개 이상을 사용합니다. EC2는 패키지 설치를 위해 퍼블릭 IPv4를 받으며 HTTP 요청은 ALB에서만 받습니다. 실습용 HTTP 구성입니다.

## 실행 순서

저장소 루트에서 시작합니다. apply 단계마다 생성 계획과 비용을 확인하세요.

```bash
cd elb-web-db
terraform -chdir=global/s3 init
terraform -chdir=global/s3 apply
bash init.sh
terraform -chdir=stage/data-stores/mysql apply
terraform -chdir=stage/services/webserver-cluster apply
curl "$(terraform -chdir=stage/services/webserver-cluster output -raw alb_url)"
```

- global/s3/terraform.tfstate는 로컬에 있습니다. 안전하게 백업하고 다른 환경에서 같은 인프라를 새로 생성하지 마세요.
- init.sh는 global 출력에서 버킷과 DynamoDB 테이블 이름을 읽어 두 서비스의 S3 백엔드를 초기화합니다. 웹의 backend.auto.tfvars.json도 생성합니다. DynamoDB 잠금은 지원 종료 예정이라 S3 잠금과 함께 사용합니다.
- MySQL 상태는 stage/data-stores/mysql/terraform.tfstate에, 웹 상태는 stage/services/webserver-cluster/terraform.tfstate에 저장합니다. 웹 실행자에게는 MySQL 상태 전체를 읽을 권한이 필요합니다.
- RDS가 관리자 비밀번호를 생성하고 Secrets Manager에 보관합니다. db_credentials.sh는 선택 사항입니다. 사용자 이름을 바꾸려면 최초 MySQL 적용 전에 수정 후 source stage/data-stores/db_credentials.sh를 실행합니다.
- 웹은 terraform_remote_state.mysql.outputs로 DB 주소, 포트, DB 이름과 보안 그룹 ID를 읽습니다. DB 변경 후 웹도 다시 적용하세요. EC2의 /etc/web-db.env에 연결 정보가 저장됩니다. /var/log/cloud-init-output.log의 MySQL TCP connection 메시지는 포트 연결만 확인합니다. SQL 로그인은 수행하지 않습니다.
- ALB 대상이 정상 상태가 되면 curl을 여러 번 실행해 서버 이름을 비교할 수 있습니다.

## 실습 종료

웹이 DB 보안 그룹 규칙을 관리하므로 웹부터 삭제합니다. **MySQL 삭제 시 최종 스냅샷을 만들지 않으므로 필요한 데이터는 먼저 백업하세요.**

```bash
terraform -chdir=stage/services/webserver-cluster destroy
terraform -chdir=stage/data-stores/mysql destroy
```

상태 버킷과 잠금 테이블에는 prevent_destroy를 설정했습니다. 두 리소스와 버킷에 보관된 이전 상태 버전은 남으며 비용이 발생할 수 있습니다.
