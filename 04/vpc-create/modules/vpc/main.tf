##### 1) VPC 생성 #####
# https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc
# "Basic usage with tags:" Reference
resource "aws_vpc" "myvpc" {
  cidr_block       = var.vpc_cidr
  instance_tenancy = var.instance_tenancy
  tags = var.vpc_tag
  enable_dns_hostnames = true
}

# IGW 생성 및 연결
resource "aws_internet_gateway" "myIGW" {
  vpc_id = aws_vpc.myvpc.id

  tags = var.IGW_tag
}

# Subnet 생성
##### 2) Subnet 생성 ######
# https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/subnet
# "Basic Usage" Reference
resource "aws_subnet" "myPubSN" {
  vpc_id = aws_vpc.myvpc.id
  cidr_block = var.subnet_cidr_block
  tags       = var.subnet_tag
  map_public_ip_on_launch = true
}

# 라우팅 테이블 생성
resource "aws_route_table" "myPubRT" {
  vpc_id = aws_vpc.myvpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.myIGW.id
  }

  tags = var.pubRT_tag
}

# 라우팅 연결
resource "aws_route_table_association" "myPubRTassoc" {
  subnet_id      = aws_subnet.myPubSN.id
  route_table_id = aws_route_table.myPubRT.id
}
