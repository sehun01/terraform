output "ec2_public_ip" {
  value = module.ec2.public_ip
}

output "ecr_url" {
  value = module.ecr.repository_url
}

output "alb_dns" {
  value = module.alb.dns_name
}

output "web_url" {
  value = var.https == null ? "http://${module.alb.dns_name}/" : "https://${var.https.domain}/"
}

output "ecs_cluster" {
  value = module.ecs.cluster_name
}

output "ecs_service" {
  value = module.ecs.service_name
}

output "pipeline_name" {
  value = module.cd.pipeline_name
}

output "connection_arn" {
  value = module.cd.connection_arn
}

output "artifact_bucket" {
  value = module.cd.bucket_name
}
