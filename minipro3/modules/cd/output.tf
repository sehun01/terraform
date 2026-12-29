output "bucket_arn" {
  value = aws_s3_bucket.artifacts.arn
}

output "bucket_name" {
  value = aws_s3_bucket.artifacts.bucket
}

output "connection_arn" {
  value = local.connection_arn
}

output "pipeline_name" {
  value = aws_codepipeline.this.name
}

