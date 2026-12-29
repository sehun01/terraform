# 모든 실행은 plan만 수행하므로 Docker와 실제 AWS 계정이 필요 없습니다.
mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_ssm_parameter" {
    defaults = { value = "ami-0123456789abcdef0" }
  }
}

variables {
  github_repository = "example/demo"
  public_key_path   = "tests/public-key.fixture"
  ssh_cidr          = "192.0.2.1/32"
}

run "default_stack" {
  command = plan
  assert {
    condition     = output.ecs_cluster == "mycluster" && output.ecs_service == "myweb-svc" && output.pipeline_name == "myPipeline" && module.ci.build_name == "mybuild"
    error_message = "기본 리소스 이름이 일치하지 않습니다."
  }
  assert {
    condition     = length(module.net.subnet_ids) == 2
    error_message = "두 서브넷이 필요합니다."
  }
}

run "reuse_connection" {
  command = plan
  variables {
    connection_arn = "arn:aws:codeconnections:ap-northeast-2:123456789012:connection/11111111-2222-3333-4444-555555555555"
    source_dir     = ""
  }
  assert {
    condition     = output.connection_arn == var.connection_arn
    error_message = "기존 연결을 재사용해야 합니다."
  }
}

run "reject_open_ssh" {
  command = plan
  variables {
    ssh_cidr = "0.0.0.0/0"
  }
  expect_failures = [var.ssh_cidr]
}

run "ecs_isolation" {
  command = plan
  module {
    source = "./modules/ecs"
  }
  variables {
    project            = "test"
    region             = "ap-northeast-2"
    vpc_id             = "vpc-12345678"
    subnet_ids         = ["subnet-12345678", "subnet-23456789"]
    alb_sg_id          = "sg-12345678"
    target_group_arn   = "arn:aws:elasticloadbalancing:ap-northeast-2:123456789012:targetgroup/myweb/1234567812345678"
    execution_role_arn = "arn:aws:iam::123456789012:role/test"
    cluster_name       = "mycluster"
    service_name       = "myweb-svc"
    task_family        = "mytask"
    container_name     = "myweb"
    port               = 80
    desired_count      = 1
    initial_image      = "example.test/myrepo:bootstrap"
    log_group          = "/ecs/mytask"
  }
  assert {
    condition = (
      one(aws_security_group.this.ingress).security_groups == toset([var.alb_sg_id]) &&
      one(aws_security_group.this.ingress).from_port == 80 &&
      one(aws_security_group.this.ingress).to_port == 80 &&
      one(aws_security_group.this.ingress).cidr_blocks == null &&
      one(aws_ecs_service.this.deployment_circuit_breaker).rollback &&
      one(aws_ecs_service.this.network_configuration).assign_public_ip
    )
    error_message = "ALB 전용 접근, 퍼블릭 IP 또는 롤백 설정을 확인하세요."
  }
}

run "pipeline_flow" {
  command = plan
  module {
    source = "./modules/cd"
  }
  variables {
    project           = "test"
    bucket_name       = "test-bucket-123456789012"
    allow_cleanup     = false
    connection_arn    = null
    github_repository = "example/demo"
    branch            = "main"
    pipeline_name     = "myPipeline"
    role_arn          = "arn:aws:iam::123456789012:role/test"
    build_name        = "mybuild"
    cluster_name      = "mycluster"
    service_name      = "myweb-svc"
  }
  assert {
    condition = (
      coalesce(aws_codepipeline.this.pipeline_type, "V1") == "V1" &&
      one(aws_codepipeline.this.stage[0].action).configuration["DetectChanges"] == "true" &&
      length(aws_codepipeline.this.trigger) == 0 &&
      length(aws_codeconnections_connection.github) == 1 &&
      !aws_s3_bucket.artifacts.force_destroy &&
      aws_s3_bucket_public_access_block.this.restrict_public_buckets &&
      [for stage in aws_codepipeline.this.stage : stage.name] == ["Source", "Build", "Deploy"] &&
      one(aws_codepipeline.this.stage[1].action).output_artifacts == one(aws_codepipeline.this.stage[2].action).input_artifacts &&
      one(aws_codepipeline.this.stage[2].action).configuration["FileName"] == "imagedefinitions.json"
    )
    error_message = "버킷 보호, 단계 순서 또는 배포 파일 전달이 올바르지 않습니다."
  }
}

run "build_from_subdirectory" {
  command = plan
  module {
    source = "./modules/ci"
  }
  variables {
    build_name     = "mybuild"
    role_arn       = "arn:aws:iam::123456789012:role/test"
    repository_url = "example.test/myrepo"
    container_name = "myweb"
    source_dir     = "minipro3"
    log_group      = "/aws/codebuild/mybuild"
  }
  assert {
    condition = (
      one(aws_codebuild_project.this.source).buildspec == "minipro3/buildspec.yml" &&
      one(aws_codebuild_project.this.source).type == "CODEPIPELINE" &&
      one(aws_codebuild_project.this.artifacts).type == "CODEPIPELINE" &&
      one(aws_codebuild_project.this.environment).privileged_mode &&
      { for item in one(aws_codebuild_project.this.environment).environment_variable : item.name => item.value }["APP_DIR"] == "minipro3/app"
    )
    error_message = "CodePipeline 연동 또는 저장소 내 경로를 확인하세요."
  }
}

run "protect_ecr" {
  command = plan
  module {
    source = "./modules/ecr"
  }
  variables {
    repository_name = "myrepo"
    allow_cleanup   = false
  }
  assert {
    condition = (
      !aws_ecr_repository.this.force_delete &&
      aws_ecr_repository.this.image_tag_mutability == "IMMUTABLE" &&
      one(aws_ecr_repository.this.image_scanning_configuration).scan_on_push &&
      jsondecode(aws_ecr_lifecycle_policy.this.policy).rules[0].selection.tagStatus == "untagged"
    )
    error_message = "ECR 삭제 보호, Push 스캔, 보존 정책을 확인하세요."
  }
}

run "optional_https_and_alarms" {
  command = plan
  module {
    source = "./modules/alb"
  }
  variables {
    project    = "test"
    vpc_id     = "vpc-12345678"
    vpc_cidr   = "10.0.0.0/16"
    subnet_ids = ["subnet-12345678", "subnet-23456789"]
    port       = 80
    https = {
      domain          = "app.example.org"
      certificate_arn = "arn:aws:acm:ap-northeast-2:123456789012:certificate/11111111-2222-3333-4444-555555555555"
    }
    alarm_topic_arn = "arn:aws:sns:ap-northeast-2:123456789012:monitor"
  }
  assert {
    condition = (
      one(aws_lb_listener.http.default_action).type == "redirect" &&
      one(one(aws_lb_listener.http.default_action).redirect).host == var.https.domain &&
      one(aws_lb_listener.https).port == 443 &&
      length(aws_cloudwatch_metric_alarm.web) == 3
    )
    error_message = "HTTPS 리디렉션, 인증서 리스너와 경보를 확인하세요."
  }
}
