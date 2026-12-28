output "vpc_id" {
    value = module.myvpc.vpc_id
}

output "subnet_id" {
  value = module.myvpc.subnet_id
}

output "public_id" {
  value = module.ec2.public_ip
}