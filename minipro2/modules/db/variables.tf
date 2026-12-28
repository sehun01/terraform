variable "name" { type = string }
variable "subnets" { type = list(string) }
variable "zones" { type = list(string) }
variable "web_sg" { type = string }
variable "vpc" { type = string }
variable "instance_type" { type = string }
