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
    key    = "stage/services/webserver-cluster/terraform.tfstate"
    region = "us-east-2"
    # 상태를 수정할 때 S3에 .tflock 파일을 만들어 동시 쓰기를 방지합니다.
    use_lockfile = true
  }
}

provider "aws" {
  region = "us-east-2"
}

# 1. MySQL에서 공유한 출력값
# 위 backend는 웹 상태를 저장하고, 아래 data는 MySQL 상태의 출력값을 읽습니다.
# key는 mysql/main.tf의 backend 경로와 같아야 하며 MySQL을 먼저 apply해야 합니다.
data "terraform_remote_state" "mysql" {
  backend = "s3"
  config = {
    bucket         = var.state_bucket
    key            = "stage/data-stores/mysql/terraform.tfstate"
    region         = "us-east-2"
    dynamodb_table = var.lock_table
    use_lockfile   = true
  }
}

# 긴 참조를 줄여서 씁니다. local.db.port는 data.terraform_remote_state.mysql.outputs.port와 같습니다.
locals {
  db = data.terraform_remote_state.mysql.outputs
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

# 2. 인터넷 -> ALB -> EC2 -> MySQL
resource "aws_security_group" "alb" {
  name   = "elb-web-db-alb"
  vpc_id = data.aws_vpc.default.id
  ingress {
    protocol    = "tcp"
    from_port   = 80
    to_port     = 80
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    protocol    = "tcp"
    from_port   = 80
    to_port     = 80
    cidr_blocks = [data.aws_vpc.default.cidr_block]
  }
}

# 인터넷에서 EC2로 직접 접속할 수 없도록 HTTP 요청의 출발지를 ALB 보안 그룹으로 제한합니다.
resource "aws_security_group" "web" {
  name   = "elb-web-db-web"
  vpc_id = data.aws_vpc.default.id
  ingress {
    protocol        = "tcp"
    from_port       = 80
    to_port         = 80
    security_groups = [aws_security_group.alb.id]
  }
  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# 규칙을 붙일 대상은 DB 보안 그룹이고, 접속을 허용할 출발지는 웹 EC2 보안 그룹입니다.
resource "aws_vpc_security_group_ingress_rule" "web_to_mysql" {
  security_group_id            = local.db.db_security_group_id
  referenced_security_group_id = aws_security_group.web.id
  ip_protocol                  = "tcp"
  from_port                    = local.db.port
  to_port                      = local.db.port
}

# 3. ALB와 대상 그룹
resource "aws_lb_target_group" "web" {
  name     = "elb-web-db-tg"
  port     = 80
  protocol = "HTTP"
  vpc_id   = data.aws_vpc.default.id
  # ALB가 각 EC2의 첫 페이지를 주기적으로 요청해 정상 응답하는 서버로 트래픽을 보냅니다.
  health_check {
    path              = "/"
    healthy_threshold = 2
    interval          = 15
  }
}

resource "aws_lb" "myALB" {
  name               = "elb-web-db-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = data.aws_subnets.default.ids
}

# 리스너가 80번 포트로 요청을 받아 대상 그룹에 전달합니다. EC2 등록은 아래 ASG에서 처리합니다.
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.myALB.arn
  port              = 80
  protocol          = "HTTP"
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.web.arn
  }
}

# 4. Amazon Linux 2023 시작 템플릿
data "aws_ami" "amazon2023AMI" {
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-kernel-*-x86_64"]
  }
}

resource "aws_launch_template" "myLT" {
  name_prefix   = "elb-web-db-"
  image_id      = data.aws_ami.amazon2023AMI.id
  instance_type = var.myLT_instance_type
  # 부팅 중 인터넷에서 Apache를 설치하기 위해 퍼블릭 IP를 할당합니다.
  network_interfaces {
    associate_public_ip_address = true
    security_groups             = [aws_security_group.web.id]
  }
  # 인스턴스 메타데이터를 조회할 때 IMDSv2 토큰을 요구합니다.
  metadata_options {
    http_tokens = "required"
  }
  # templatefile로 셸 스크립트에 DB 정보를 채운 뒤 시작 템플릿이 요구하는 Base64 형식으로 변환합니다.
  user_data = base64encode(templatefile("${path.module}/user_data.sh", {
    db_host = local.db.address
    db_port = local.db.port
    db_name = local.db.db_name
  }))
}

# 5. EC2 두 대 유지
resource "aws_autoscaling_group" "myASG" {
  name = "elb-web-db-asg"
  # 최소, 희망, 최대 수량이 모두 2이므로 장애가 난 인스턴스를 교체해 두 대를 유지합니다.
  min_size          = 2
  desired_capacity  = 2
  max_size          = 2
  health_check_type = "ELB"
  # Apache가 설치되는 동안 ASG가 상태 검사 실패로 인스턴스를 교체하지 않도록 유예합니다.
  health_check_grace_period = 300
  vpc_zone_identifier       = data.aws_subnets.default.ids
  target_group_arns         = [aws_lb_target_group.web.arn]
  # 대상 그룹이 ALB에 연결되고 DB 접근 규칙이 생성된 뒤 EC2를 시작합니다.
  depends_on = [aws_lb_listener.http, aws_vpc_security_group_ingress_rule.web_to_mysql]

  launch_template {
    id      = aws_launch_template.myLT.id
    version = aws_launch_template.myLT.latest_version
  }
  # 시작 템플릿 버전이 바뀌면 기존 EC2도 순차 교체합니다. 두 대 중 최소 한 대를 정상 상태로 유지하는 설정입니다.
  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
    }
  }
  tag {
    key                 = "Name"
    value               = "elb-web-db-web"
    propagate_at_launch = true
  }
}
