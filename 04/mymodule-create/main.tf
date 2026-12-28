provider "aws" {
  region = "us-east-2"
}

# module "net" {
#   source = "./modules/net"

# }

module "ec2" {
  source = "./modules/ec2"

}
