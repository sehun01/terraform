provider "aws" {
  region = var.aws_region
}


terraform {
  backend "s3" {
    bucket = "mybucket-01012123"
    key    = "global/s3/terraform.tfstate"
    region = "us-east-2"
    use_lockfile = true
  }
}


resource "aws_s3_bucket" "myTFstate" {
  bucket = "mybucket-01012123"
  force_destroy = true
  tags = {
    Name        = "My TFstate"
  }
}







# # https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket
# resource "aws_s3_bucket" "terraform_state" {

#   # 버킷 값은 유일한 이름을 지정해야 한다.
#   bucket = "bucket"    # 자신의 생일로 bucket-년-월일로 지정한다.
  
#   # https://developer.hashicorp.com/terraform/language/meta-arguments/lifecycle
#   force_destroy = true

# #  # 코드 이력을 관리하기 위해 상태 파일의 버전 관리를 활성화 한다.
# #  versioning {
# #    enabled = true
# #  }
# #
# #  # 서버 측 암호화를 활성화 한다.
# #  server_side_encryption_configuration {
# #    rule {
# #      apply_server_side_encryption_by_default {
# #        sse_algorithm = "AES256"
# #      }
# #    }
# #  }
  
#   tags = {
#     Name = "My bucket"
#   }
# }