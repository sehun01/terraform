# 개별 EC2 주소가 바뀌어도 브라우저에서는 이 ALB 주소로 접속합니다.
output "alb_url" {
  value = "http://${aws_lb.myALB.dns_name}"
}

# AWS 콘솔에서 EC2 두 대를 관리하는 Auto Scaling 그룹을 찾을 때 사용하는 이름입니다.
output "asg_name" {
  value = aws_autoscaling_group.myASG.name
}
