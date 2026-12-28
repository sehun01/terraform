# RDS의 CPU와 메모리 사양을 결정합니다. EC2 인스턴스 유형과 별개입니다.
variable "instance_class" {
  type    = string
  default = "db.t3.micro"
}

# db_credentials.sh의 TF_VAR_db_username을 설정하면 아래 기본값 대신 사용합니다.
variable "db_username" {
  type    = string
  default = "dbadmin"
}
