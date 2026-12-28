# Provider 설정
provider "aws" {
  region = var.region
}

# VPC 생성
resource "aws_vpc" "main" {
  cidr_block       = var.vpc_cidr
  instance_tenancy = "default"
  tags = {
    Name     = "Main"
    Location = "Seoul"
  }
}

# Subnet 생성
resource "aws_subnet" "subnets" {
  # CIDR 하나당 서브넷 하나를 생성합니다. count.index는 0부터 시작합니다.
  count  = length(var.vsubnet_cidr)
  vpc_id = aws_vpc.main.id

  cidr_block        = var.vsubnet_cidr[count.index]
  availability_zone = element(data.aws_availability_zones.asz.names, count.index)

  tags = {
    Name     = "Subnet-${count.index + 1}"
    Admin    = "lsh"
    Location = "Seoul"
  }
}
