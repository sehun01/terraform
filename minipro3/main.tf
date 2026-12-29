terraform {
  required_version = ">= 1.9, < 2.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }
}

# 모든 모듈이 서울 리전과 같은 태그를 사용합니다.
provider "aws" {
  region = var.region
  default_tags {
    tags = merge(var.tags, { Project = var.project, ManagedBy = "Terraform" })
  }
}

data "aws_caller_identity" "current" {}

locals {
  # Terraform 실행 호스트의 절대 경로로 Windows 드라이브를 구분합니다.
  windows_host = can(regex("^[A-Za-z]:", abspath(path.root)))
  account_id   = data.aws_caller_identity.current.account_id
  build_log    = "/aws/codebuild/${var.build_name}"
  ecs_log      = "/ecs/${var.task_family}"
  port         = 80
}

module "net" {
  source         = "./modules/net"
  project        = var.project
  vpc_cidr       = var.vpc_cidr
  public_subnets = var.public_subnets
}

module "iam" {
  source         = "./modules/iam"
  project        = var.project
  region         = var.region
  account_id     = local.account_id
  repository_arn = module.ecr.repository_arn
  bucket_arn     = module.cd.bucket_arn
  connection_arn = module.cd.connection_arn
  build_name     = var.build_name
  build_log      = local.build_log
  ecs_log        = local.ecs_log
  cluster_name   = var.cluster_name
  service_name   = var.service_name
  task_family    = var.task_family
}

module "ec2" {
  source           = "./modules/ec2"
  project          = var.project
  vpc_id           = module.net.vpc_id
  subnet_id        = module.net.subnet_ids[0]
  instance_type    = var.instance_type
  public_key       = trimspace(file(pathexpand(var.public_key_path)))
  ssh_cidr         = var.ssh_cidr
  instance_profile = module.iam.instance_profile
}

module "ecr" {
  source          = "./modules/ecr"
  repository_name = var.repository_name
  allow_cleanup   = var.allow_cleanup
}

module "alb" {
  source          = "./modules/alb"
  https           = var.https
  alarm_topic_arn = var.alarm_topic_arn
  vpc_cidr        = var.vpc_cidr
  project         = var.project
  vpc_id          = module.net.vpc_id
  subnet_ids      = module.net.subnet_ids
  port            = local.port
}

module "ecs" {
  source             = "./modules/ecs"
  project            = var.project
  region             = var.region
  vpc_id             = module.net.vpc_id
  subnet_ids         = module.net.subnet_ids
  alb_sg_id          = module.alb.security_group_id
  target_group_arn   = module.alb.target_group_arn
  execution_role_arn = module.iam.execution_role_arn
  cluster_name       = var.cluster_name
  service_name       = var.service_name
  task_family        = var.task_family
  container_name     = var.container_name
  port               = local.port
  desired_count      = var.desired_count
  initial_image      = terraform_data.bootstrap.output
  log_group          = local.ecs_log
}

module "ci" {
  source         = "./modules/ci"
  build_name     = var.build_name
  role_arn       = module.iam.build_role_arn
  repository_url = module.ecr.repository_url
  container_name = var.container_name
  source_dir     = var.source_dir
  log_group      = local.build_log
}

module "cd" {
  source            = "./modules/cd"
  project           = var.project
  bucket_name       = "${var.project}-artifacts-${local.account_id}-${var.region}"
  allow_cleanup     = var.allow_cleanup
  connection_arn    = var.connection_arn
  github_repository = var.github_repository
  branch            = var.github_branch
  pipeline_name     = var.pipeline_name
  role_arn          = module.iam.pipeline_role_arn
  build_name        = module.ci.build_name
  cluster_name      = module.ecs.cluster_name
  service_name      = module.ecs.service_name
}

# 최초 생성 시에만 로컬 Docker로 초기 이미지를 올립니다.
# 애플리케이션 파일은 교체 조건에 넣지 않습니다. 이후 변경은 GitHub Push로 배포합니다.
resource "terraform_data" "bootstrap" {
  input            = "${module.ecr.repository_url}:bootstrap"
  triggers_replace = module.ecr.repository_url

  provisioner "local-exec" {
    interpreter = local.windows_host ? ["pwsh", "-NoProfile", "-NonInteractive", "-File"] : ["bash"]
    command     = local.windows_host ? "${path.module}/scripts/bootstrap.ps1" : "${path.module}/scripts/bootstrap.sh"
    environment = {
      IMAGE_URI  = self.input
      AWS_REGION = var.region
    }
  }
}
