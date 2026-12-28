# output 이름은 다른 코드에서 값을 찾을 때 쓰는 이름입니다.
# 예를 들어 init.sh는 terraform output -raw s3_bucket_id로 실제 버킷 이름을 읽습니다.
output "s3_bucket_id" {
  value = aws_s3_bucket.myTFstate.id
}

# ARN은 IAM 정책 등에서 AWS 리소스를 식별하는 값입니다. 백엔드 설정에는 버킷 이름을 씁니다.
output "s3_bucket_arn" {
  value = aws_s3_bucket.myTFstate.arn
}

# 두 서비스가 같은 테이블을 사용해도 상태 파일 경로가 달라 잠금은 따로 관리됩니다.
output "dynamodb_table_name" {
  value = aws_dynamodb_table.locks.name
}

output "dynamodb_table_arn" {
  value = aws_dynamodb_table.locks.arn
}

# web에서 MySQL 원격 상태를 읽을 때 쓰는 입력 파일입니다.
# 아래 두 키는 웹의 variables.tf에 선언한 변수 이름과 일치해야 합니다.
output "web_inputs" {
  value = {
    state_bucket = aws_s3_bucket.myTFstate.id
    lock_table   = aws_dynamodb_table.locks.name
  }
}
