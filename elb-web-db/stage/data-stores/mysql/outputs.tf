# apply 후 이 출력값들이 MySQL 상태 파일에 저장됩니다.
# 웹에서는 data.terraform_remote_state.mysql.outputs.address로 DB 호스트 이름을 읽습니다.
output "address" {
  value = aws_db_instance.mysql.address
}

output "port" {
  value = aws_db_instance.mysql.port
}

# 웹이 이 ID로 DB 보안 그룹을 찾아 EC2에서 오는 연결만 허용하는 규칙을 추가합니다.
output "db_security_group_id" {
  value = aws_security_group.mysql.id
}

output "db_name" {
  value = aws_db_instance.mysql.db_name
}
