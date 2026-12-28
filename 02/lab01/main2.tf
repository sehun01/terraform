#####################
# 1. Security Group
# 2. Latest Ubuntu AMI
# 3. Key Pair
# 4. EC2 Instance
# 5. Output
#####################

# 1. Security Group
resource "aws_security_group" "mySG" {
  name        = "mySG"
  description = "Allow SSH, HTTP, HTTPS and all outbound traffic"
  vpc_id      = aws_vpc.myVPC.id

  tags = {
    Name = "mySG"
  }
}

# Inbound - SSH
resource "aws_vpc_security_group_ingress_rule" "mySG_22" {
  security_group_id = aws_security_group.mySG.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 22
  to_port           = 22
  ip_protocol       = "tcp"
}

# Inbound - HTTP
resource "aws_vpc_security_group_ingress_rule" "mySG_80" {
  security_group_id = aws_security_group.mySG.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
}

# Inbound - HTTPS
resource "aws_vpc_security_group_ingress_rule" "mySG_443" {
  security_group_id = aws_security_group.mySG.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
}

# Outbound - All Traffic
resource "aws_vpc_security_group_egress_rule" "mySG_all" {
  security_group_id = aws_security_group.mySG.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

# 2. Latest Ubuntu 26.04 LTS AMI
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-resolute-26.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

# 3. Key Pair
resource "aws_key_pair" "mykeypair2" {
  key_name   = "mykeypair2"
  public_key = file(pathexpand("~/.ssh/id_rsa.pub"))
}

# 4. EC2 Instance
resource "aws_instance" "example" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.myPubSN.id
  vpc_security_group_ids      = [aws_security_group.mySG.id]
  associate_public_ip_address = true

  key_name = aws_key_pair.mykeypair2.key_name

  user_data_replace_on_change = true

  user_data = <<-EOF
    #!/bin/bash
    set -e
    export DEBIAN_FRONTEND=noninteractive

    apt-get update
    apt-get install -y apache2

    echo "My Web Server Test Page" > /var/www/html/index.html

    systemctl enable --now apache2
  EOF

  tags = {
    Name = "mypublic"
  }
}

# 5. Output
output "ec2_public_ip" {
  value = aws_instance.example.public_ip
}

output "ec2_private_ip" {
  value = aws_instance.example.private_ip
}

output "ec2_public_dns" {
  value = aws_instance.example.public_dns
}

output "ubuntu_ami_id" {
  value = data.aws_ami.ubuntu.id
}

output "ubuntu_ami_name" {
  value = data.aws_ami.ubuntu.name
}

output "web_url" {
  value = "http://${aws_instance.example.public_ip}"
}

output "ssh_command" {
  value = "ssh -i ~/.ssh/id_rsa ubuntu@${aws_instance.example.public_ip}"
}
