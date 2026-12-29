# 테스트를 통과한 이미지를 저장하고 Push할 때 취약점 스캔을 요청합니다.
resource "aws_ecr_repository" "this" {
  name                 = var.repository_name
  image_tag_mutability = "IMMUTABLE"
  force_delete         = var.allow_cleanup

  image_scanning_configuration {
    scan_on_push = true
  }
}

# 초기 이미지와 태그가 있는 배포 이미지는 유지하고 고아 이미지만 정리합니다.
resource "aws_ecr_lifecycle_policy" "this" {
  repository = aws_ecr_repository.this.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Expire untagged images after 7 days"
      selection = {
        tagStatus   = "untagged"
        countType   = "sinceImagePushed"
        countUnit   = "days"
        countNumber = 7
      }
      action = { type = "expire" }
    }]
  })
}
