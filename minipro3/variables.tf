variable "project" {
  description = "AWS 리소스 이름 접두어"
  type        = string
  default     = "minipro3"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,17}[a-z0-9]$", var.project))
    error_message = "소문자로 시작하는 3~19자의 소문자, 숫자, 하이픈을 사용하세요. 마지막에 하이픈을 넣을 수 없습니다."
  }
}

variable "region" {
  type    = string
  default = "ap-northeast-2"
}

variable "tags" {
  type    = map(string)
  default = { Environment = "lab" }
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "public_subnets" {
  description = "public_subnet"
  type        = map(string)
  default = {
    ap-northeast-2a = "10.0.1.0/24"
    ap-northeast-2c = "10.0.2.0/24"
  }
  validation {
    condition     = length(var.public_subnets) == 2
    error_message = "ALB용으로 서로 다른 가용 영역 두 곳을 지정하세요."
  }
}

variable "ssh_cidr" {
  description = "SSH에 사용할 공인 IPv4 주소 한 개 (/32)"
  type        = string
  validation {
    condition     = can(cidrnetmask(var.ssh_cidr)) && endswith(var.ssh_cidr, "/32")
    error_message = "SSH 접속 주소는 IPv4/32 형식이어야 합니다."
  }
}

variable "public_key_path" {
  description = "기존 OpenSSH 공개키(.pub)의 로컬 경로"
  type        = string
  validation {
    condition     = can(regex("^(ssh-rsa|ssh-ed25519) ", trimspace(file(pathexpand(var.public_key_path)))))
    error_message = "읽을 수 있는 RSA 또는 ED25519 OpenSSH 공개키 파일을 지정하세요."
  }
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "repository_name" {
  type    = string
  default = "myrepo"
}

variable "cluster_name" {
  type    = string
  default = "mycluster"
}

variable "task_family" {
  type    = string
  default = "mytask"
}

variable "service_name" {
  type    = string
  default = "myweb-svc"
}

variable "container_name" {
  type    = string
  default = "myweb"
  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,255}$", var.container_name))
    error_message = "컨테이너 이름에는 영문, 숫자, 밑줄, 하이픈만 사용하세요."
  }
}

variable "desired_count" {
  type    = number
  default = 1
  validation {
    condition     = var.desired_count >= 1 && floor(var.desired_count) == var.desired_count
    error_message = "태스크 수는 1 이상의 정수여야 합니다."
  }
}

variable "build_name" {
  type    = string
  default = "mybuild"
}

variable "pipeline_name" {
  type    = string
  default = "myPipeline"
}

variable "github_repository" {
  description = "대소문자를 구분하는 GitHub 소유자/저장소 이름"
  type        = string
  validation {
    condition     = can(regex("^[A-Za-z0-9-]+/[A-Za-z0-9_.-]+$", var.github_repository))
    error_message = "URL 대신 owner/repository 형식으로 입력하세요."
  }
}

variable "github_branch" {
  type    = string
  default = "main"
}

variable "source_dir" {
  description = "GitHub 저장소 루트 기준 프로젝트 경로. 단독 저장소면 빈 문자열"
  type        = string
  default     = "minipro3"
  validation {
    condition     = var.source_dir == "" || can(regex("^[a-zA-Z0-9_-]+(/[a-zA-Z0-9_-]+)*$", var.source_dir))
    error_message = "앞뒤 슬래시 없이 상대 경로를 입력하세요."
  }
}

variable "connection_arn" {
  description = "기존 GitHub Connection ARN. null이면 새로 만듭니다."
  type        = string
  default     = null
  validation {
    condition     = var.connection_arn == null || can(regex("^arn:aws:(codeconnections|codestar-connections):${var.region}:[0-9]{12}:connection/[a-fA-F0-9-]+$", var.connection_arn))
    error_message = "동일 리전의 전체 Connection ARN 또는 null을 입력하세요."
  }
}

variable "allow_cleanup" {
  description = "true로 적용하면 이후 저장소와 버킷 삭제 시 내부 데이터도 삭제됩니다."
  type        = bool
  default     = false
}

# 도메인의 DNS가 ALB를 가리키고 서울 리전에서 인증서 발급이 끝난 뒤 설정합니다.
variable "https" {
  type = object({
    domain          = string
    certificate_arn = string
  })
  default = null
  validation {
    condition = var.https == null ? true : (
      can(regex("^[a-zA-Z0-9-]+(\\.[a-zA-Z0-9-]+)+$", var.https.domain)) &&
      can(regex("^arn:aws:acm:${var.region}:[0-9]{12}:certificate/[a-fA-F0-9-]+$", var.https.certificate_arn))
    )
    error_message = "도메인 이름과 ALB와 같은 리전에서 발급된 ACM 인증서 ARN을 입력하세요."
  }
}

variable "alarm_topic_arn" {
  description = "기존 SNS 주제 ARN을 입력하면 ALB 상태와 오류 경보를 생성합니다."
  type        = string
  default     = null
  validation {
    condition     = var.alarm_topic_arn == null || can(regex("^arn:aws:sns:${var.region}:[0-9]{12}:[a-zA-Z0-9_-]+$", var.alarm_topic_arn))
    error_message = "ALB와 같은 리전의 SNS 표준 주제 ARN을 지정하세요."
  }
}
