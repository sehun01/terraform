# HTTP와 선택한 HTTPS만 공개하고, 백엔드로의 연결은 VPC 내부 웹 포트로 제한합니다.
resource "aws_security_group" "this" {
  name   = "${var.project}-alb"
  vpc_id = var.vpc_id

  ingress {
    protocol    = "tcp"
    from_port   = var.port
    to_port     = var.port
    cidr_blocks = ["0.0.0.0/0"]
  }
  dynamic "ingress" {
    for_each = var.https == null ? [] : [443]
    content {
      protocol    = "tcp"
      from_port   = ingress.value
      to_port     = ingress.value
      cidr_blocks = ["0.0.0.0/0"]
    }
  }
  egress {
    protocol    = "tcp"
    from_port   = var.port
    to_port     = var.port
    cidr_blocks = [var.vpc_cidr]
  }
}

# 두 가용 영역에서 인터넷 요청을 수신합니다.
resource "aws_lb" "this" {
  name                       = "${var.project}-alb"
  internal                   = false
  drop_invalid_header_fields = true
  load_balancer_type         = "application"
  subnets                    = var.subnet_ids
  security_groups            = [aws_security_group.this.id]
}

# awsvpc 네트워크의 태스크를 IP로 등록합니다.
resource "aws_lb_target_group" "this" {
  name                 = "${var.project}-web"
  vpc_id               = var.vpc_id
  target_type          = "ip"
  protocol             = "HTTP"
  port                 = var.port
  deregistration_delay = 30

  health_check {
    path                = "/"
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

# 수신 요청을 정상 태스크로 전달합니다.
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
  port              = var.port
  protocol          = "HTTP"

  default_action {
    type             = var.https == null ? "forward" : "redirect"
    target_group_arn = var.https == null ? aws_lb_target_group.this.arn : null

    dynamic "redirect" {
      for_each = var.https == null ? [] : [var.https.domain]
      content {
        host        = redirect.value
        protocol    = "HTTPS"
        port        = "443"
        status_code = "HTTP_301"
      }
    }
  }

  depends_on = [aws_lb_listener.https]
}

# 인증서가 준비된 경우에만 TLS를 종료하고 기존 대상 그룹으로 전달합니다.
resource "aws_lb_listener" "https" {
  count             = var.https == null ? 0 : 1
  load_balancer_arn = aws_lb.this.arn
  port              = 443
  protocol          = "HTTPS"
  certificate_arn   = var.https.certificate_arn
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this.arn
  }
}
