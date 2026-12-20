# Offline plans with mocked AWS data; no cloud resources are created.
mock_provider "aws" {
  override_during = plan
}

variables {
  identifier          = "test-db-module"
  vpc_id              = "vpc-0123456789abcdef0"
  subnet_ids          = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  allowed_cidrs       = ["10.0.1.0/24"]
  deletion_protection = false
  skip_final_snapshot = true
}

override_data {
  override_during = plan
  target          = data.aws_subnet.selected[0]
  values          = { availability_zone = "us-east-1a", vpc_id = "vpc-0123456789abcdef0" }
}
override_data {
  override_during = plan
  target          = data.aws_subnet.selected[1]
  values          = { availability_zone = "us-east-1b", vpc_id = "vpc-0123456789abcdef0" }
}

run "rds_postgres" {
  command = plan
  variables { use_aurora = false }
  override_data {
    override_during = plan
    target          = data.aws_rds_engine_version.selected
    values          = { version_actual = "16.6", parameter_group_family = "postgres16" }
  }
  assert {
    condition     = length(aws_db_instance.main) == 1 && length(aws_rds_cluster.main) == 0 && output.port == 5432
    error_message = "Expected a single PostgreSQL RDS instance."
  }
  assert {
    condition     = aws_db_instance.main[0].publicly_accessible == false && aws_db_instance.main[0].storage_encrypted && aws_db_instance.main[0].manage_master_user_password
    error_message = "Database must be private, encrypted and use managed credentials."
  }
  assert {
    condition     = toset([for p in aws_db_parameter_group.main.parameter : p.name]) == toset(["max_connections", "log_statement", "work_mem"])
    error_message = "PostgreSQL parameters missing."
  }
}

run "rds_mysql" {
  command = plan
  variables {
    engine     = "mysql"
    use_aurora = false
    multi_az   = true
  }
  override_data {
    override_during = plan
    target          = data.aws_rds_engine_version.selected
    values          = { version_actual = "8.0.40", parameter_group_family = "mysql8.0" }
  }
  assert {
    condition     = length(aws_db_instance.main) == 1 && length(aws_rds_cluster.main) == 0 && output.engine == "mysql" && output.port == 3306 && aws_db_instance.main[0].multi_az
    error_message = "Expected multi-AZ MySQL RDS."
  }
  assert {
    condition     = toset([for p in aws_db_parameter_group.main.parameter : p.name]) == toset(["max_connections", "slow_query_log", "long_query_time"])
    error_message = "MySQL-safe parameters missing."
  }
}

run "aurora_postgres" {
  command = plan
  variables { use_aurora = true }
  override_data {
    override_during = plan
    target          = data.aws_rds_engine_version.selected
    values          = { version_actual = "16.6", parameter_group_family = "aurora-postgresql16" }
  }
  assert {
    condition     = length(aws_db_instance.main) == 0 && length(aws_rds_cluster.main) == 1 && length(aws_rds_cluster_instance.writer) == 1 && length(aws_rds_cluster_instance.reader) == 0 && output.engine == "aurora-postgresql"
    error_message = "Expected one Aurora PostgreSQL cluster and writer only."
  }
  assert {
    condition     = length(aws_rds_cluster_parameter_group.main) == 1 && !aws_rds_cluster_instance.writer[0].publicly_accessible && aws_rds_cluster.main[0].storage_encrypted
    error_message = "Expected a private encrypted Aurora cluster and cluster parameter group."
  }
}

run "aurora_mysql_ha" {
  command = plan
  variables {
    use_aurora = true
    engine     = "mysql"
    multi_az   = true
  }
  override_data {
    override_during = plan
    target          = data.aws_rds_engine_version.selected
    values          = { version_actual = "8.0.mysql_aurora.3.08.0", parameter_group_family = "aurora-mysql8.0" }
  }
  assert {
    condition     = length(aws_db_instance.main) == 0 && length(aws_rds_cluster_instance.writer) == 1 && length(aws_rds_cluster_instance.reader) == 1 && output.engine == "aurora-mysql" && output.port == 3306
    error_message = "Expected an Aurora MySQL writer and reader."
  }
  assert {
    condition     = aws_rds_cluster_instance.writer[0].availability_zone != aws_rds_cluster_instance.reader[0].availability_zone
    error_message = "Writer and reader must be in distinct AZs."
  }
}
