# 1) Security Group - 8080/tcp
# 2) EC2
#################################

# 1) Security Group
resource "aws_security_group" "mysg" {
  name        = "mysg"
  description = "Allow 8080/tcp inbound traffic and all outbound traffic"

  tags = {
    Name = "mysg"
  }
}

# Inbound Rule
resource "aws_vpc_security_group_ingress_rule" "allow_80" {
  security_group_id = aws_security_group.mysg.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  ip_protocol       = "tcp"
  to_port           = 80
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

  user_data_replace_on_change = true

  user_data = <<-EOF
#!/bin/bash
sudo apt update
sudo apt install -y apache2
echo 'HELLO' > /var/www/html/index.html
systemctl enable --now apache2
EOF

  tags = {
    Name = "myinstance"
  }
}