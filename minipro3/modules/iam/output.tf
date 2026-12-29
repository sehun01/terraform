output "ec2_role_arn" {
  value      = aws_iam_role.service["ec2"].arn
  depends_on = [aws_iam_role_policy.ec2]
}

output "execution_role_arn" {
  value      = aws_iam_role.service["execution"].arn
  depends_on = [aws_iam_role_policy.execution]
}

output "build_role_arn" {
  value      = aws_iam_role.service["build"].arn
  depends_on = [aws_iam_role_policy.build]
}

output "pipeline_role_arn" {
  value      = aws_iam_role.service["pipeline"].arn
  depends_on = [aws_iam_role_policy.pipeline]
}

output "instance_profile" {
  value      = aws_iam_instance_profile.this.name
  depends_on = [aws_iam_role_policy.ec2]
}

