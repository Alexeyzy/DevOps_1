resource "aws_rds_cluster_parameter_group" "main" {
  count       = var.use_aurora ? 1 : 0
  name_prefix = "${var.identifier}-cluster-"
  family      = data.aws_rds_engine_version.selected.parameter_group_family
  description = "Aurora cluster parameter group"
  dynamic "parameter" {
    for_each = var.cluster_parameters
    content {
      name         = parameter.key
      value        = parameter.value.value
      apply_method = parameter.value.apply_method
    }
  }
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_rds_cluster" "main" {
  count = var.use_aurora ? 1 : 0

  cluster_identifier              = var.identifier
  engine                          = local.engine
  engine_mode                     = "provisioned"
  engine_version                  = data.aws_rds_engine_version.selected.version_actual
  database_name                   = var.database_name
  master_username                 = var.master_username
  master_password                 = var.master_password
  manage_master_user_password     = local.managed_password ? true : null
  port                            = local.port
  storage_encrypted               = true
  db_subnet_group_name            = aws_db_subnet_group.main.name
  vpc_security_group_ids          = [aws_security_group.main.id]
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.main[0].name
  backup_retention_period         = var.backup_retention_period
  deletion_protection             = var.deletion_protection
  skip_final_snapshot             = var.skip_final_snapshot
  final_snapshot_identifier       = var.skip_final_snapshot ? null : "${var.identifier}-aurora-final"
  copy_tags_to_snapshot           = true
  delete_automated_backups        = true
}

# Create the writer before any reader so it is the initial primary instance.
resource "aws_rds_cluster_instance" "writer" {
  count                   = var.use_aurora ? 1 : 0
  identifier              = "${var.identifier}-writer"
  cluster_identifier      = aws_rds_cluster.main[0].id
  engine                  = aws_rds_cluster.main[0].engine
  engine_version          = aws_rds_cluster.main[0].engine_version
  instance_class          = local.instance_class
  availability_zone       = local.subnet_azs[0]
  db_subnet_group_name    = aws_db_subnet_group.main.name
  db_parameter_group_name = aws_db_parameter_group.main.name
  publicly_accessible     = false
  promotion_tier          = 0
}

# Aurora storage is multi-AZ by design. For compute HA, add a reader in a different AZ.
resource "aws_rds_cluster_instance" "reader" {
  count                   = var.use_aurora && var.multi_az ? 1 : 0
  identifier              = "${var.identifier}-reader"
  cluster_identifier      = aws_rds_cluster.main[0].id
  engine                  = aws_rds_cluster.main[0].engine
  engine_version          = aws_rds_cluster.main[0].engine_version
  instance_class          = local.instance_class
  availability_zone       = local.subnet_azs[1]
  db_subnet_group_name    = aws_db_subnet_group.main.name
  db_parameter_group_name = aws_db_parameter_group.main.name
  publicly_accessible     = false
  promotion_tier          = 1
  depends_on              = [aws_rds_cluster_instance.writer]
}
