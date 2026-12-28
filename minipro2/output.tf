output "url" { value = "http://${module.alb.dns}" }
output "writer_endpoint" { value = module.db.writer }
output "reader_endpoint" { value = module.db.reader }
output "web_instance_ids" { value = module.web.instance_ids }
