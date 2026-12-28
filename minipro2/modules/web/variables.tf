variable "name" { type = string }
variable "subnets" { type = list(string) }
variable "web_sg" { type = string }
variable "target" { type = string }
variable "instance_type" { type = string }
variable "endpoint" { type = string }
variable "secret" { type = string }
