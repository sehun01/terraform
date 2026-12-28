# 0. Basic Infra
# 1. TG
# 2. ALB

# 3. LT
# 4. ASG(target_group_arns)

# 0. Basic Infra
# default vpc

data "aws_vpc" "default" {
    default = true
}
# default subnet(public subnet)
data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# 1. TG
    # SG
resource "aws_security_group" "mySG_TG" {
  name        = "mySG_TG"
  description = "Allow 80/tcp inbound traffic and all outbound traffic"
  vpc_id      = data.aws_vpc.default.id

  tags = var.mySG_TG_tag
}

resource "aws_vpc_security_group_ingress_rule" "allow_80_ipv4" {
  security_group_id = aws_security_group.mySG_TG.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = var.http80
  ip_protocol       = "tcp"
  to_port           = var.http80
  tags = {
    Name = "mySG_TG_ingress"
  }
}


resource "aws_vpc_security_group_egress_rule" "allow_all_traffic_ipv4" {
  security_group_id = aws_security_group.mySG_TG.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1" # semantically equivalent to all ports
tags = {
    Name = "mySG-TG_egress"
  }
}

# 1. TG

resource "aws_lb_target_group" "myALB-TG" {
  name     = "myALB-TG"
  port     = var.http80
  protocol = "HTTP"
  vpc_id   = data.aws_vpc.default.id
}

 

# 2. ALB
resource "aws_lb" "myALB" {
  name               = "myALB"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.mySG_TG.id]
  subnets            = data.aws_subnets.default.ids
  
}

resource "aws_lb_listener" "myALB_listener" {
  load_balancer_arn = aws_lb.myALB.arn
  port              = var.http80
  protocol          = "HTTP"
 
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.myALB-TG.arn
  }
}
# 3. LT


    # SG 필요.
    
    # AMI Amazon
    data "aws_ami" "amazon2023AMI" {
  most_recent = true

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*.0-kernel-6.18-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  owners = ["137112412989"]  # Canonical
}


    # LT
resource "aws_launch_template" "myLT" {
  name = "myLT"
    # AMI Amazon
  image_id = data.aws_ami.amazon2023AMI.id
    instance_type = var.myLT_instance_type
    key_name = "mykeypair"
  instance_initiated_shutdown_behavior = "terminate"



  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
    instance_metadata_tags      = "enabled"
  }



  vpc_security_group_ids = [aws_security_group.mySG_TG.id]


  user_data = filebase64("user_data.sh")
}

# 4. ASG(target_group_arns)
# 주의 target group arns
resource "aws_autoscaling_group" "myASG" {
  name                      = "myASG"
  max_size                  = 2
  min_size                  = 2

  health_check_type         = "ELB"

  vpc_zone_identifier       = data.aws_subnets.default.ids

  target_group_arns = [aws_lb_target_group.myALB-TG.arn]
  depends_on = [ aws_lb_target_group.myALB-TG ]


    launch_template {
    id = aws_launch_template.myLT.id
    version = "$Latest"
  }
  
  tag {
    key                 = "Name"
    value               = "myASG"
    propagate_at_launch = true
  }
}
