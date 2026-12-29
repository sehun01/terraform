# 소스 ZIP과 배포 산출물을 보관합니다. 기본값은 비어 있지 않은 버킷 삭제를 거부합니다.
resource "aws_s3_bucket" "artifacts" {
  bucket        = var.bucket_name
  force_destroy = var.allow_cleanup
}

# ACL과 버킷 정책을 통한 퍼블릭 접근을 모두 차단합니다.
resource "aws_s3_bucket_public_access_block" "this" {
  bucket                  = aws_s3_bucket.artifacts.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# AWS 관리형 S3 암호화를 명시적으로 설정합니다.
resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  bucket = aws_s3_bucket.artifacts.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# 실습 결과물은 14일 후 정리합니다.
resource "aws_s3_bucket_lifecycle_configuration" "this" {
  bucket = aws_s3_bucket.artifacts.id
  rule {
    id     = "expire-artifacts"
    status = "Enabled"
    filter {}
    expiration {
      days = 14
    }
  }
}

# 기존 연결이 없을 때만 생성합니다. GitHub App 최초 승인은 콘솔에서 진행합니다.
resource "aws_codeconnections_connection" "github" {
  count         = var.connection_arn == null ? 1 : 0
  name          = "${var.project}-github"
  provider_type = "GitHub"
}

locals {
  connection_arn = var.connection_arn == null ? aws_codeconnections_connection.github[0].arn : var.connection_arn
}

# 선행 단계가 성공해야 다음 단계가 실행됩니다.
resource "aws_codepipeline" "this" {
  name          = var.pipeline_name
  pipeline_type = "V2"
  role_arn      = var.role_arn

  artifact_store {
    location = aws_s3_bucket.artifacts.bucket
    type     = "S3"
  }

  # 지정 브랜치의 Push는 V2 트리거 한 곳에서 처리합니다.
  trigger {
    provider_type = "CodeStarSourceConnection"
    git_configuration {
      source_action_name = "GitHub"
      push {
        branches {
          includes = [var.branch]
        }
      }
    }
  }

  # 수동 실행에도 동일한 브랜치를 사용합니다.
  stage {
    name = "Source"
    action {
      name             = "GitHub"
      category         = "Source"
      owner            = "AWS"
      provider         = "CodeStarSourceConnection"
      version          = "1"
      output_artifacts = ["SourceZip"]
      configuration = {
        ConnectionArn        = local.connection_arn
        FullRepositoryId     = var.github_repository
        BranchName           = var.branch
        DetectChanges        = "false"
        OutputArtifactFormat = "CODE_ZIP"
      }
    }
  }

  # 빌드와 테스트를 통과한 이미지 주소만 배포 단계로 전달합니다.
  stage {
    name = "Build"
    action {
      name             = "DockerBuild"
      category         = "Build"
      owner            = "AWS"
      provider         = "CodeBuild"
      version          = "1"
      input_artifacts  = ["SourceZip"]
      output_artifacts = ["DeployFiles"]
      configuration    = { ProjectName = var.build_name }
    }
  }

  # ECS 표준 배포가 서비스의 현재 태스크 정의를 바탕으로 새 리비전을 만듭니다.
  stage {
    name = "Deploy"
    action {
      name            = "DeployECS"
      category        = "Deploy"
      owner           = "AWS"
      provider        = "ECS"
      version         = "1"
      input_artifacts = ["DeployFiles"]
      configuration = {
        ClusterName = var.cluster_name
        ServiceName = var.service_name
        FileName    = "imagedefinitions.json"
      }
    }
  }

  depends_on = [
    aws_s3_bucket_public_access_block.this,
    aws_s3_bucket_server_side_encryption_configuration.this
  ]
}
