# Fargate 태스크를 실행할 논리적 클러스터입니다.
resource "aws_ecs_cluster" "this" {
  name = var.cluster_name
}

# 퍼블릭 IP가 있어도 ALB 보안 그룹에서 보낸 HTTP 요청만 받습니다.
resource "aws_security_group" "this" {
  name   = "${var.project}-ecs"
  vpc_id = var.vpc_id
  ingress {
    protocol        = "tcp"
    from_port       = var.port
    to_port         = var.port
    security_groups = [var.alb_sg_id]
  }
  egress {
    protocol    = "tcp"
    from_port   = 443
    to_port     = 443
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# Nginx의 표준 출력과 오류 로그를 7일 동안 보관합니다.
resource "aws_cloudwatch_log_group" "this" {
  name              = var.log_group
  retention_in_days = 7
}

# 초기 리비전입니다. 이후 배포에서는 CodePipeline이 이미지 주소를 교체합니다.
resource "aws_ecs_task_definition" "this" {
  family                   = var.task_family
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = var.execution_role_arn

  container_definitions = jsonencode([{
    name         = var.container_name
    image        = var.initial_image
    essential    = true
    portMappings = [{ containerPort = var.port, protocol = "tcp" }]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.this.name
        awslogs-region        = var.region
        awslogs-stream-prefix = "web"
      }
    }
  }])
}

# 새 태스크가 정상화된 후 이전 태스크를 종료합니다. 실패 시 직전 성공 배포로 복구합니다.
resource "aws_ecs_service" "this" {
  name                               = var.service_name
  cluster                            = aws_ecs_cluster.this.arn
  task_definition                    = aws_ecs_task_definition.this.arn
  launch_type                        = "FARGATE"
  desired_count                      = var.desired_count
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200
  health_check_grace_period_seconds  = 30
  wait_for_steady_state              = true

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = var.subnet_ids
    security_groups  = [aws_security_group.this.id]
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = var.target_group_arn
    container_name   = var.container_name
    container_port   = var.port
  }

  # Terraform 재적용 시 서비스가 CD가 배포한 최신 리비전을 계속 사용합니다.
  lifecycle {
    ignore_changes = [task_definition]
  }
}
