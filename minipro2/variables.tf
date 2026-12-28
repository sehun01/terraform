variable "name" {
  type    = string
  default = "minipro2"
  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,19}$", var.name))
    error_message = "Use 3-20 lowercase letters or digits starting with a letter."
  }
}
variable "web_type" {
  type    = string
  default = "t3.micro"
}
variable "db_type" {
  type    = string
  default = "db.t4g.medium"
}
variable "http_cidr" {
  type    = string
  default = "0.0.0.0/0"
}
