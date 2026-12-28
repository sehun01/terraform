variable "aws_region" {
  default = "us-east-2"
}

variable "mySG_TG_tag" {
  default = {
    Name = "mySG_TG"
  }
}

variable "http80" {
  default = 80  
}

variable "myLT_instance_type" {
  default = "t3.micro"
}

