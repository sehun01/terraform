output "dns_name" {
  value = aws_lb.this.dns_name
}

output "security_group_id" {
  value = aws_security_group.this.id
}

output "target_group_arn" {
  value = aws_lb_target_group.this.arn
  # ECS 서비스 생성 시 대상 그룹이 이미 ALB에 연결되어 있어야 합니다.
  depends_on = [aws_lb_listener.http, aws_lb_listener.https]
}

