module "network" {
  source = "./modules/network"
  name   = var.name
}
module "alb" {
  source    = "./modules/alb"
  name      = var.name
  vpc       = module.network.vpc
  subnets   = module.network.public
  http_cidr = var.http_cidr
}
module "db" {
  source        = "./modules/db"
  name          = var.name
  subnets       = module.network.private
  zones         = module.network.zones
  web_sg        = module.alb.web_sg
  vpc           = module.network.vpc
  instance_type = var.db_type
}
module "web" {
  source        = "./modules/web"
  name          = var.name
  subnets       = module.network.private
  web_sg        = module.alb.web_sg
  target        = module.alb.target
  instance_type = var.web_type
  endpoint      = module.db.writer
  secret        = module.db.secret
  depends_on    = [module.network, module.alb, module.db]
}
