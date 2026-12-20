resource "aws_db_instance" "main" {
  count = var.use_aurora ? 0 : 1

  identifier                  = var.identifier
  engine                      = local.engine
  engine_version              = data.aws_rds_engine_version.selected.version_actual
  instance_class              = local.instance_class
  allocated_storage           = var.allocated_storage
  storage_type                = "gp3"
  storage_encrypted           = true
  db_name                     = var.database_name
  username                    = var.master_username
  password                    = var.master_password
  manage_master_user_password = local.managed_password ? true : null
  port                        = local.port
  multi_az                    = var.multi_az
  publicly_accessible         = false
  db_subnet_group_name        = aws_db_subnet_group.main.name
  vpc_security_group_ids      = [aws_security_group.main.id]
  parameter_group_name        = aws_db_parameter_group.main.name
  backup_retention_period     = var.backup_retention_period
  deletion_protection         = var.deletion_protection
  skip_final_snapshot         = var.skip_final_snapshot
  final_snapshot_identifier   = var.skip_final_snapshot ? null : "${var.identifier}-rds-final"
  copy_tags_to_snapshot       = true
  delete_automated_backups    = true
  auto_minor_version_upgrade  = true
}
