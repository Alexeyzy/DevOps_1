output "state_bucket_name" {
  value = module.s3_backend.bucket_name
}

output "state_bucket_url" {
  value = module.s3_backend.bucket_url
}

output "lock_table_name" {
  value = module.s3_backend.table_name
}

output "backend_region" {
  value      = var.aws_region
  depends_on = [module.s3_backend]
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "public_subnet_ids" {
  value = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  value = module.vpc.private_subnet_ids
}

output "nat_gateway_id" {
  value = module.vpc.nat_gateway_id
}

output "ecr_repository_url" {
  value = module.ecr.repository_url
}


output "cluster_name" {
  value = module.eks.cluster_name
}

output "cluster_endpoint" {
  value = module.eks.cluster_endpoint
}

output "node_group_name" {
  value = module.eks.node_group_name
}

output "jenkins_url" {
  value = var.enable_platform ? module.jenkins[0].jenkins_url : null
}

output "jenkins_port_forward" {
  value = var.enable_platform ? module.jenkins[0].port_forward_command : null
}

output "argocd_port_forward" {
  value = var.enable_platform ? module.argo_cd[0].port_forward_command : null
}
