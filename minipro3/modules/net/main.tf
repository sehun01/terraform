# VPC의 DNS 기능은 EC2와 Fargate가 ECR 등의 주소를 조회할 때 사용합니다.
resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "${var.project}-vpc" }
}

# 인터넷 게이트웨이 한 개를 두 가용 영역에서 공유합니다.
resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.project}-igw" }
}

# 퍼블릭 IP는 필요한 EC2와 ECS에서만 명시적으로 할당합니다.
resource "aws_subnet" "public" {
  for_each          = var.public_subnets
  vpc_id            = aws_vpc.this.id
  availability_zone = each.key
  cidr_block        = each.value
  tags              = { Name = "${var.project}-public-${each.key}" }
}

# NAT Gateway 없이 인터넷으로 나가는 기본 경로입니다.
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }
  tags = { Name = "${var.project}-public" }
}

# 서브넷별로 같은 라우팅 테이블을 연결합니다.
resource "aws_route_table_association" "public" {
  for_each       = aws_subnet.public
  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}
