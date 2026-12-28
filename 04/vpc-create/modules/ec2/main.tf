# 1) Security Group - 8080/tcp
# 2) EC2
#################################

# 1) Security Group
resource "aws_security_group" "mysg" {
  name        = "mysg"
  description = "Allow 80/tcp, 22/ssh inbound traffic and all outbound traffic"
  vpc_id = var.vpc_id
  tags = var.ec2_tag
}

# Inbound Rule
resource "aws_vpc_security_group_ingress_rule" "allow_80" {
  security_group_id = aws_security_group.mysg.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = var.port80
  ip_protocol       = "tcp"
  to_port           = var.port80
}

resource "aws_vpc_security_group_ingress_rule" "allow_22" {
  security_group_id = aws_security_group.mysg.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 22
  ip_protocol       = "tcp"
  to_port           = 22
}

# Outbound Rule
resource "aws_vpc_security_group_egress_rule" "allow_all_traffic_ipv4" {
  security_group_id = aws_security_group.mysg.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}




# 2) EC2
resource "aws_instance" "myinstance" {
  ami                    = "ami-0f96abf95aafa8434"
  instance_type          = "t3.micro"
  vpc_security_group_ids = [aws_security_group.mysg.id]
  key_name               = "mykeypair"
  subnet_id = var.subnet_id
  user_data_replace_on_change = true

  user_data = file("user_data.sh")

  tags = {
    Name = "myinstance"
  }
}