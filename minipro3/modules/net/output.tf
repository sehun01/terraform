output "vpc_id" {
  value = aws_vpc.this.id
}

output "subnet_ids" {
  value = [for subnet in aws_subnet.public : subnet.id]
  # EC2 초기 설치와 ECS 이미지 다운로드 전 인터넷 경로를 준비합니다.
  depends_on = [aws_route_table_association.public]
}

