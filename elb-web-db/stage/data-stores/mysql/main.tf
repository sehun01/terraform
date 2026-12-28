terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # 버킷과 잠금 테이블 이름은 init.sh에서 전달합니다.
  backend "s3" {
    # 현재 폴더가 관리하는 리소스의 상태 파일을 저장할 S3 객체 경로입니다.
    key    = "stage/data-stores/mysql/terraform.tfstate"
    region = "us-east-2"
    # 상태를 수정할 때 S3에 .tflock 파일을 만들어 동시 쓰기를 방지합니다.
    use_lockfile = true
  }
}

provider "aws" {
  region = "us-east-2"
}

# data는 이미 존재하는 기본 VPC를 조회합니다. 새 VPC를 만들 때는 resource를 사용합니다.
data "aws_vpc" "default" {
  default = true
}

# 두 필터를 모두 만족하는 서브넷, 즉 이 VPC에서 가용 영역별로 제공하는 기본 서브넷만 조회합니다.
data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
  filter {
    name   = "default-for-az"
    values = ["true"]
  }
}

# RDS가 DB를 배치할 수 있는 서브넷 목록입니다. 최소 두 가용 영역이 필요합니다.
resource "aws_db_subnet_group" "mysql" {
  name       = "elb-web-db-mysql"
  subnet_ids = data.aws_subnets.default.ids
}

# 웹 서비스에서 EC2 보안 그룹을 만든 후 3306 인바운드 규칙을 추가합니다.
resource "aws_security_group" "mysql" {
  name   = "elb-web-db-mysql"
  vpc_id = data.aws_vpc.default.id
}

# MySQL 인스턴스 한 대를 생성합니다. var로 시작하는 값의 기본값은 variables.tf에 있습니다.
resource "aws_db_instance" "mysql" {
  identifier        = "elb-web-db-mysql"
  engine            = "mysql"
  instance_class    = var.instance_class
  allocated_storage = 20
  storage_encrypted = true
  db_name           = "appdb"
  username          = var.db_username
  # RDS가 관리자 비밀번호를 생성하고 Secrets Manager에 저장합니다.
  manage_master_user_password = true
  # 기본 퍼블릭 서브넷을 사용해도 DB에는 퍼블릭 IP를 할당하지 않습니다.
  publicly_accessible    = false
  db_subnet_group_name   = aws_db_subnet_group.mysql.name
  vpc_security_group_ids = [aws_security_group.mysql.id]
  # 실습용 설정입니다. DB를 삭제할 때 최종 스냅샷을 만들지 않으므로 필요한 데이터는 미리 백업하세요.
  skip_final_snapshot = true
}
