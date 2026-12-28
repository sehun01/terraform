# 0. Provider 설정
# 1. VPC 생성
resource "aws_vpc" "my_vpc" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "myVPC"
  }
}

# 2. Internet Gateway 생성
resource "aws_internet_gateway" "myIGW" {
  vpc_id = aws_vpc.my_vpc.id

  tags = {
    Name = "myIGW"
  }
}

# 3. Public Subnet 생성
resource "aws_subnet" "my_PubSN" {
  vpc_id                  = aws_vpc.my_vpc.id
  cidr_block              = "10.0.1.0/24"
  map_public_ip_on_launch = true

  tags = {
    Name = "my_PubSN"
  }
}

# 4. Route Table 생성
resource "aws_route_table" "my_PubRT" {
  vpc_id = aws_vpc.my_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.myIGW.id
  }

  tags = {
    Name = "my_PubRT"
  }
}

# 5. Route Table과 Subnet 연결
resource "aws_route_table_association" "myPubRTassoc" {
  subnet_id      = aws_subnet.my_PubSN.id
  route_table_id = aws_route_table.my_PubRT.id
}

# 6. Security Group 생성
resource "aws_security_group" "mySG" {
  name        = "mySG"
  description = "Allow HTTP inbound and all outbound traffic"
  vpc_id      = aws_vpc.my_vpc.id

  tags = {
    Name = "mySG"
  }
}

# 6-1. Inbound HTTP 허용
resource "aws_vpc_security_group_ingress_rule" "allow_80_ipv4" {
  security_group_id = aws_security_group.mySG.id
  cidr_ipv4         = "0.0.0.0/0"

  ip_protocol = "-1"

  tags = {
    Name = "mySG_ingress_80"
  }
}

# 6-2. Outbound 전체 허용
resource "aws_vpc_security_group_egress_rule" "allow_all_traffic_ipv4" {
  security_group_id = aws_security_group.mySG.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"

  tags = {
    Name = "mySG_egress"
  }
}

# 7. Amazon Linux 2023 AMI 조회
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

  owners = ["137112412989"] # Amazon
}

# 8. Key Pair 생성
resource "aws_key_pair" "developer" {
  key_name   = "developer-key"
  public_key = file(pathexpand("~/.ssh/id_ed25519.pub"))
}

# 9. EC2 생성
resource "aws_instance" "myDevEC2" {
  ami                         = data.aws_ami.amazon2023AMI.id
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.my_PubSN.id
  vpc_security_group_ids      = [aws_security_group.mySG.id]
  key_name                    = aws_key_pair.developer.key_name
  user_data_replace_on_change = true
  user_data                   = <<-EOF
              #!/bin/bash
              dnf install -y httpd
              echo "Hello World" > /var/www/html/index.html
              systemctl enable --now httpd
              EOF

  depends_on = [
    aws_route_table_association.myPubRTassoc,
    aws_vpc_security_group_egress_rule.allow_all_traffic_ipv4
  ]

  tags = {
    Name = "developer"
  }

  # provisioner
  # self.public_ip
  # templatefile(path, vars)
  # Provisioner
  provisioner "local-exec" {
    command = templatefile("${path.module}/config.tftpl", {
      hostname     = self.public_ip
      user         = "ec2-user"
      identityfile = "~/.ssh/id_ed25519"
    })
  }
}

