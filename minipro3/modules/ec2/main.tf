# AWS가 공개하는 최신 Amazon Linux 2023 x86_64 AMI를 최초 생성 시 조회합니다.
data "aws_ssm_parameter" "ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

# 개인키는 로컬에 보관하고 공개키만 EC2에 등록합니다.
resource "aws_key_pair" "this" {
  key_name   = "${var.project}-key"
  public_key = var.public_key
}

# 테스트 서버의 Docker 포트는 외부에 공개하지 않습니다.
resource "aws_security_group" "this" {
  name   = "${var.project}-ec2"
  vpc_id = var.vpc_id

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.ssh_cidr]
  }

  # 패키지 다운로드와 ECR 통신
  dynamic "egress" {
    for_each = [80, 443]
    content {
      from_port   = egress.value
      to_port     = egress.value
      protocol    = "tcp"
      cidr_blocks = ["0.0.0.0/0"]
    }
  }
}

# 부팅 시 Docker와 Git을 설치하고 재부팅 후에도 Docker를 시작합니다.
resource "aws_instance" "this" {
  ami                         = data.aws_ssm_parameter.ami.value
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  associate_public_ip_address = true
  vpc_security_group_ids      = [aws_security_group.this.id]
  key_name                    = aws_key_pair.this.key_name
  iam_instance_profile        = var.instance_profile
  tags                        = { Name = "${var.project}-test" }

  metadata_options {
    http_tokens = "required"
  }
  root_block_device {
    encrypted = true
  }

  user_data = <<-SCRIPT
    #!/bin/bash
    set -eu
    dnf install -y docker git
    systemctl enable --now docker
    usermod -aG docker ec2-user
  SCRIPT

  # SSM 최신 버전 변경만으로 실습 서버가 교체되지 않도록 합니다.
  lifecycle {
    ignore_changes = [ami]
  }
}
