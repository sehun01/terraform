# 빌드 로그를 짧게 보관해 실습 비용을 줄입니다.
resource "aws_cloudwatch_log_group" "this" {
  name              = var.log_group
  retention_in_days = 7
}

# Source와 결과 파일은 모두 CodePipeline을 통해 전달합니다.
resource "aws_codebuild_project" "this" {
  name          = var.build_name
  service_role  = var.role_arn
  build_timeout = 15

  source {
    type      = "CODEPIPELINE"
    buildspec = var.source_dir == "" ? "buildspec.yml" : "${var.source_dir}/buildspec.yml"
  }
  artifacts {
    type = "CODEPIPELINE"
  }

  # 관리형 Amazon Linux 2023 환경에서 Docker 데몬 사용을 허용합니다.
  environment {
    compute_type    = "BUILD_GENERAL1_SMALL"
    image           = "aws/codebuild/amazonlinux-x86_64-standard:5.0"
    type            = "LINUX_CONTAINER"
    privileged_mode = true

    dynamic "environment_variable" {
      for_each = {
        REPOSITORY_URL = var.repository_url
        CONTAINER_NAME = var.container_name
        APP_DIR        = var.source_dir == "" ? "app" : "${var.source_dir}/app"
      }
      content {
        name  = environment_variable.key
        value = environment_variable.value
      }
    }
  }

  logs_config {
    cloudwatch_logs {
      status      = "ENABLED"
      group_name  = aws_cloudwatch_log_group.this.name
      stream_name = "docker"
    }
  }
}
