resource "aws_security_group" "db" {
  name_prefix = "${var.name}-db-"
  vpc_id      = var.vpc
  ingress {
    protocol        = "tcp"
    from_port       = 3306
    to_port         = 3306
    security_groups = [var.web_sg]
  }

}
resource "aws_db_subnet_group" "this" {
  name       = var.name
  subnet_ids = var.subnets
}
resource "aws_rds_cluster" "this" {
  cluster_identifier          = var.name
  engine                      = "aurora-mysql"
  engine_version              = data.aws_rds_engine_version.mysql.version
  database_name               = "appdb"
  master_username             = "dbadmin"
  manage_master_user_password = true
  storage_encrypted           = true
  db_subnet_group_name        = aws_db_subnet_group.this.name
  vpc_security_group_ids      = [aws_security_group.db.id]
  skip_final_snapshot         = true
}
resource "aws_rds_cluster_instance" "this" {
  count                = 2
  identifier           = "${var.name}-db-${count.index + 1}"
  cluster_identifier   = aws_rds_cluster.this.id
  engine               = aws_rds_cluster.this.engine
  engine_version       = aws_rds_cluster.this.engine_version
  instance_class       = var.instance_type
  availability_zone    = var.zones[count.index]
  db_subnet_group_name = aws_db_subnet_group.this.name
  publicly_accessible  = false
}

data "aws_rds_engine_version" "mysql" {
  engine                 = "aurora-mysql"
  parameter_group_family = "aurora-mysql8.0"
  latest                 = true
}
