# init.sh가 생성한 backend.auto.tfvars.json에서 버킷과 잠금 테이블 이름을 읽습니다.
variable "state_bucket" {
  type = string
}

variable "lock_table" {
  type = string
}

# ASG가 새 EC2를 시작할 때 사용할 인스턴스 유형입니다.
variable "myLT_instance_type" {
  type    = string
  default = "t3.micro"
}
