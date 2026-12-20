locals {
  # Accept PostgreSQL/MySQL in both modes; map to the Aurora engine as necessary.
  is_postgres      = contains(["postgres", "aurora-postgresql"], var.engine)
  engine           = var.use_aurora ? (local.is_postgres ? "aurora-postgresql" : "aurora-mysql") : (local.is_postgres ? "postgres" : "mysql")
  port             = local.is_postgres ? 5432 : 3306
  instance_class   = coalesce(var.instance_class, var.use_aurora ? "db.t3.medium" : "db.t3.micro")
  managed_password = var.master_password == null
  subnet_azs       = distinct([for subnet in data.aws_subnet.selected : subnet.availability_zone])
  postgres_parameters = {
    max_connections = { value = "50", apply_method = "pending-reboot" }
    log_statement   = { value = "ddl", apply_method = "immediate" }
    work_mem        = { value = "4096", apply_method = "immediate" }
  }
  mysql_parameters = {
    max_connections = { value = "50", apply_method = "immediate" }
    slow_query_log  = { value = "1", apply_method = "immediate" }
    long_query_time = { value = "2", apply_method = "immediate" }
  }
  parameters = merge(local.is_postgres ? tomap(local.postgres_parameters) : tomap(local.mysql_parameters), var.parameters)
}

data "aws_rds_engine_version" "selected" {
  engine       = local.engine
  version      = var.engine_version
  default_only = var.engine_version == null
  latest       = var.engine_version == null
}

data "aws_subnet" "selected" {
  count = length(var.subnet_ids)
  id    = var.subnet_ids[count.index]
}

resource "aws_db_subnet_group" "main" {
  name       = "${var.identifier}-subnets"
  subnet_ids = var.subnet_ids
  lifecycle {
    precondition {
      condition     = length(local.subnet_azs) >= 2 && alltrue([for s in data.aws_subnet.selected : s.vpc_id == var.vpc_id])
      error_message = "Provide subnets in at least two AZs of the specified VPC."
    }
  }
}

resource "aws_security_group" "main" {
  name        = "${var.identifier}-db"
  description = "Database ingress from explicitly permitted clients only"
  vpc_id      = var.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "cidr" {
  for_each          = toset(var.allowed_cidrs)
  security_group_id = aws_security_group.main.id
  cidr_ipv4         = each.value
  ip_protocol       = "tcp"
  from_port         = local.port
  to_port           = local.port
}

# Count allows caller-provided SG IDs that are not yet known during plan.
resource "aws_vpc_security_group_ingress_rule" "client" {
  count                        = length(var.allowed_security_group_ids)
  security_group_id            = aws_security_group.main.id
  referenced_security_group_id = var.allowed_security_group_ids[count.index]
  ip_protocol                  = "tcp"
  from_port                    = local.port
  to_port                      = local.port
}

resource "aws_db_parameter_group" "main" {
  name_prefix = "${var.identifier}-instance-"
  family      = data.aws_rds_engine_version.selected.parameter_group_family
  description = "Database instance parameters for ${local.engine}"
  dynamic "parameter" {
    for_each = local.parameters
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
