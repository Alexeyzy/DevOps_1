output "database_type" { value = var.use_aurora ? "aurora" : "rds" }
output "identifier" { value = var.identifier }
output "engine" { value = local.engine }
output "engine_version" { value = var.use_aurora ? aws_rds_cluster.main[0].engine_version_actual : aws_db_instance.main[0].engine_version_actual }
output "endpoint" { value = var.use_aurora ? aws_rds_cluster.main[0].endpoint : aws_db_instance.main[0].address }
output "reader_endpoint" { value = var.use_aurora ? aws_rds_cluster.main[0].reader_endpoint : null }
output "port" { value = local.port }
output "security_group_id" { value = aws_security_group.main.id }
output "subnet_group_name" { value = aws_db_subnet_group.main.name }
output "parameter_group_name" { value = aws_db_parameter_group.main.name }
output "cluster_parameter_group_name" { value = var.use_aurora ? aws_rds_cluster_parameter_group.main[0].name : null }
output "master_secret_arn" {
  description = "ARN only, never the database password. Null for externally supplied password."
  value       = try(var.use_aurora ? aws_rds_cluster.main[0].master_user_secret[0].secret_arn : aws_db_instance.main[0].master_user_secret[0].secret_arn, null)
}
