# ● VPC 생성
# ● IGW 생성 및 VPC 연결
# ● Public Subnet 생성
# ● Routing Table 생성 및 Public Subnet에 연결

resource "aws_vpc" "myvpc2" {
  cidr_block = var.myvpc2
}


resource "aws_internet_gateway" "IGW2" {
  vpc_id = aws_vpc.myvpc2.id

  tags = myIGW2
}

resource "aws_subnet" "mypubsub2" {
  vpc_id     = aws_vpc.myvpc2.id
  cidr_block = "10.0.1.0/24"

  tags = {
    Name = "mypubsub2"
  }
}

resource "aws_route_table" "myRT2" {
  vpc_id = aws_vpc.myvpc2.id

  route {
    cidr_block = "10.0.1.0/24"
    gateway_id = aws_internet_gateway.myIGW2.id
  }

  tags = {
    Name = "myRT2"
  }
}

resource "aws_route_table_association" "myRT2assoc" {
  subnet_id      = aws_subnet.mypubsub2.id
  route_table_id = aws_route_table.myRT2.id
}
