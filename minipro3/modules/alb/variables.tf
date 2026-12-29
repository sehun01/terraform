variable "project" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "vpc_cidr" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
}

variable "port" {
  type = number
}

variable "https" {
  type = object({
    domain          = string
    certificate_arn = string
  })
  default = null
}

variable "alarm_topic_arn" {
  type    = string
  default = null
}
