# required_version은 Terraform 실행 파일의 버전 조건입니다.
# required_providers는 AWS API를 호출할 플러그인을 지정합니다. ~> 6.0은 6.x를 허용합니다.
terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

# 이 폴더의 리소스를 생성할 AWS 리전입니다. 두 서비스의 S3 백엔드도 같은 리전을 사용합니다.
provider "aws" {    
  region = "us-east-2"
}

# 최초 버킷 생성 전에도 실행할 수 있도록 global 상태는 로컬에 보관합니다.
resource "aws_s3_bucket" "myTFstate" {
  # Terraform이 접두사 뒤에 고유한 문자열을 붙입니다. apply 후 terraform output -raw s3_bucket_id로 실제 이름을 확인합니다.
  bucket_prefix = "elb-web-db-state-"
  # 상태 파일이 담긴 버킷을 실수로 삭제하거나 교체하는 계획을 차단합니다.
  lifecycle {
    prevent_destroy = false
  }
}

# 상태 파일을 덮어써도 이전 버전을 복구할 수 있습니다.
# 아래의 .id 참조를 보고 Terraform이 버킷을 먼저 생성합니다.
resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.myTFstate.id
  versioning_configuration {
    status = "Enabled"
  }
}

# 상태 파일에는 민감한 값이 들어갈 수 있어 ACL과 버킷 정책을 통한 공개를 차단합니다.
resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.myTFstate.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# 상태 파일은 S3에 저장하고, 동시에 같은 상태를 수정하지 못하도록 DynamoDB에 잠금 정보를 기록합니다.
# DynamoDB 잠금은 지원 종료 예정이어서 두 서비스에서 S3 잠금도 함께 사용합니다.
resource "aws_dynamodb_table" "locks" {
  name = "elb-web-db-locks"
  # 읽기와 쓰기 용량을 미리 지정하지 않고 요청량에 따라 과금합니다.
  billing_mode = "PAY_PER_REQUEST"
  # S3 백엔드가 요구하는 파티션 키 이름은 LockID이고 자료형은 문자열(S)입니다.
  hash_key = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }
  lifecycle {
    prevent_destroy = false
  }
}
