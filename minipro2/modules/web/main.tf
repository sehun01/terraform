data "aws_ami" "amazon2023AMI" {
  most_recent = true
  owners      = ["137112412989"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*.0-kernel-6.18-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "aws_key_pair" "minipro2key" {
  key_name   = "minipro2key"
  public_key = file(pathexpand("~/.ssh/id_ed25519.pub"))
}

resource "aws_iam_role" "web" {
  name_prefix = "${var.name}-web-"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}
resource "aws_iam_role_policy" "secret" {
  role = aws_iam_role.web.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action   = "secretsmanager:GetSecretValue"
      Effect   = "Allow"
      Resource = var.secret
    }]
  })
}
resource "aws_iam_instance_profile" "web" {
  role = aws_iam_role.web.name
}

resource "aws_instance" "web" {
  count                       = length(var.subnets)
  ami                         = data.aws_ami.amazon2023AMI.id
  instance_type               = var.instance_type
  subnet_id                   = var.subnets[count.index]
  vpc_security_group_ids      = [var.web_sg]
  key_name                    = aws_key_pair.minipro2key.key_name
  iam_instance_profile        = aws_iam_instance_profile.web.name
  user_data_replace_on_change = true

  metadata_options { http_tokens = "required" }

  user_data = templatefile("${path.module}/user_data.sh.tftpl", {
    endpoint = var.endpoint
    secret   = var.secret
  })

  tags       = { Name = "${var.name}-web-${count.index + 1}" }
  depends_on = [aws_iam_role_policy.secret]
}

resource "aws_lb_target_group_attachment" "web" {
  count            = length(var.subnets)
  target_group_arn = var.target
  target_id        = aws_instance.web[count.index].id
  port             = 80
}
