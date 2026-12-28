output "vpc" { value = aws_vpc.this.id }
output "public" { value = aws_subnet.public[*].id }
output "private" { value = aws_subnet.private[*].id }
output "zones" { value = local.zones }
