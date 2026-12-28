variable "ec2_tag" {  
    default = {Name = "mysg"}
}

variable "port80" {
  default = 80
}

variable "vpc_id" {
  description = "VPC ID"
  type = string
}

variable "subnet_id" {
  description = "Public Subnet ID"
  type = string
}