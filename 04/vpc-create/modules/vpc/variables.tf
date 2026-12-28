variable "vpc_cidr" {
    default = "10.0.0.0/16"
}

variable "vpc_tag" {
  default = {
    Name = "myVPC"
  }
}

variable "instance_tenancy" {
    type = string
  default = "default"
}

variable "IGW_tag" {
  default = {
    Name = "myIGW"
  }
}

variable "subnet_cidr_block" {
  default = "10.0.1.0/24"
}

variable "subnet_tag" {
  default = { Name = "myPubSN"}
}

variable "pubRT_tag" {
  default = {Name = "myPubRT"}
}