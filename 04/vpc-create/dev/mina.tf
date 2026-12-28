provider "aws" {
  region = "us-east-2"
}

module "myvpc" {
  source = "../modules/vpc"

  vpc_cidr = "172.16.0.0/16"
  subnet_cidr_block = "172.16.0.0/16"
  
}

module "ec2" {
  source = "../modules/ec2"
  vpc_id = module.myvpc.vpc_id
  subnet_id = module.myvpc.subnet_id
}