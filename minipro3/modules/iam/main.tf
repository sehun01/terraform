locals {
  principals = {
    ec2       = "ec2.amazonaws.com"
    execution = "ecs-tasks.amazonaws.com"
    build     = "codebuild.amazonaws.com"
    pipeline  = "codepipeline.amazonaws.com"
  }
  scope = "${var.region}:${var.account_id}"

  # 인증 토큰 API에는 저장소 ARN을 지정할 수 없습니다. 실제 이미지 접근은 아래에서 제한합니다.
  login = {
    Effect   = "Allow"
    Action   = ["ecr:GetAuthorizationToken"]
    Resource = "*"
  }
  pull = {
    Effect   = "Allow"
    Action   = ["ecr:BatchCheckLayerAvailability", "ecr:GetDownloadUrlForLayer", "ecr:BatchGetImage"]
    Resource = var.repository_arn
  }
  log_actions = ["logs:CreateLogStream", "logs:PutLogEvents"]
  artifacts = {
    Effect   = "Allow"
    Action   = ["s3:GetObject", "s3:GetObjectVersion", "s3:PutObject"]
    Resource = "${var.bucket_arn}/*"
  }
}

# 서비스별로 서로 다른 신뢰 정책을 적용합니다.
resource "aws_iam_role" "service" {
  for_each = local.principals
  name     = "${var.project}-${each.key}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = each.value }
      Action    = "sts:AssumeRole"
    }]
  })
}

# 테스트 서버는 지정 저장소의 이미지를 내려받을 수 있습니다.
resource "aws_iam_role_policy" "ec2" {
  name = "pull-test-image"
  role = aws_iam_role.service["ec2"].id
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [local.login, local.pull]
  })
}

# EC2가 장기 액세스 키 없이 임시 자격 증명을 받도록 합니다.
resource "aws_iam_instance_profile" "this" {
  name = "${var.project}-ec2"
  role = aws_iam_role.service["ec2"].name
}

# Fargate 에이전트만 이미지 다운로드와 해당 로그 그룹 쓰기 권한을 가집니다.
resource "aws_iam_role_policy" "execution" {
  name = "pull-and-log"
  role = aws_iam_role.service["execution"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [local.login, local.pull, {
      Effect   = "Allow"
      Action   = local.log_actions
      Resource = "arn:aws:logs:${local.scope}:log-group:${var.ecs_log}:log-stream:*"
    }]
  })
}

# 빌드 역할은 지정 저장소에 Push하고 빌드 결과와 로그를 기록합니다.
resource "aws_iam_role_policy" "build" {
  name = "build-and-push"
  role = aws_iam_role.service["build"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      local.login, local.pull, local.artifacts,
      {
        Effect   = "Allow"
        Action   = ["ecr:DescribeImageScanFindings", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage"]
        Resource = var.repository_arn
      },
      {
        Effect   = "Allow"
        Action   = local.log_actions
        Resource = "arn:aws:logs:${local.scope}:log-group:${var.build_log}:log-stream:*"
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetBucketAcl", "s3:GetBucketLocation"]
        Resource = var.bucket_arn
      }
    ]
  })
}

# 서비스와 프로젝트 ARN은 입력 이름으로 계산해 리소스 생성 순환을 피합니다.
resource "aws_iam_role_policy" "pipeline" {
  name = "source-build-deploy"
  role = aws_iam_role.service["pipeline"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      local.artifacts,
      {
        Effect   = "Allow"
        Action   = ["s3:GetBucketVersioning", "s3:GetBucketAcl", "s3:GetBucketLocation"]
        Resource = var.bucket_arn
      },
      {
        Effect   = "Allow"
        Action   = ["codeconnections:UseConnection", "codestar-connections:UseConnection"]
        Resource = var.connection_arn
      },
      {
        Effect   = "Allow"
        Action   = ["codebuild:StartBuild", "codebuild:BatchGetBuilds"]
        Resource = "arn:aws:codebuild:${local.scope}:project/${var.build_name}"
      },
      {
        Effect   = "Allow"
        Action   = ["ecs:DescribeServices", "ecs:UpdateService"]
        Resource = "arn:aws:ecs:${local.scope}:service/${var.cluster_name}/${var.service_name}"
      },
      {
        Effect    = "Allow"
        Action    = ["ecs:DescribeTaskDefinition"]
        Resource  = "*"
        Condition = { StringEquals = { "aws:RequestedRegion" = var.region } }
      },
      {
        Effect   = "Allow"
        Action   = ["ecs:RegisterTaskDefinition"]
        Resource = "arn:aws:ecs:${local.scope}:task-definition/${var.task_family}:*"
      },
      {
        Effect    = "Allow"
        Action    = ["ecs:TagResource"]
        Resource  = "arn:aws:ecs:${local.scope}:task-definition/${var.task_family}:*"
        Condition = { StringEquals = { "ecs:CreateAction" = "RegisterTaskDefinition" } }
      },
      {
        Effect    = "Allow"
        Action    = ["iam:PassRole"]
        Resource  = aws_iam_role.service["execution"].arn
        Condition = { StringEquals = { "iam:PassedToService" = ["ecs-tasks.amazonaws.com", "ecs.amazonaws.com"] } }
      }
    ]
  })
}
