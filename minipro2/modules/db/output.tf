output "writer" { value = aws_rds_cluster.this.endpoint }
output "reader" { value = aws_rds_cluster.this.reader_endpoint }
output "secret" { value = aws_rds_cluster.this.master_user_secret[0].secret_arn }
