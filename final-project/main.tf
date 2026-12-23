provider "aws" {
  region = var.aws_region
  default_tags {
    tags = {
      Project = "final-project"
      Owner   = var.resource_prefix
    }
  }
}

module "vpc" {
  source             = "./modules/vpc"
  vpc_name           = "${var.resource_prefix}-vpc"
  vpc_cidr_block     = var.vpc_cidr_block
  public_subnets     = [for i in range(1, 4) : cidrsubnet(var.vpc_cidr_block, 8, i)]
  private_subnets    = [for i in range(4, 7) : cidrsubnet(var.vpc_cidr_block, 8, i)]
  availability_zones = var.availability_zones
  enable_nat_gateway = true
}

module "rds" {
  source                     = "./modules/rds"
  identifier                 = var.resource_prefix
  vpc_id                     = module.vpc.vpc_id
  subnet_ids                 = module.vpc.private_subnet_ids
  use_aurora                 = var.use_aurora
  engine                     = var.engine
  engine_version             = var.engine_version
  instance_class             = var.instance_class
  multi_az                   = var.multi_az
  allowed_cidrs              = var.allowed_cidrs
  allowed_security_group_ids = concat([module.eks.cluster_security_group_id], var.allowed_security_group_ids)
  database_name              = var.database_name
  master_username            = var.master_username
  master_password            = var.master_password
  allocated_storage          = var.allocated_storage
  backup_retention_period    = var.backup_retention_period
  deletion_protection        = var.deletion_protection
  skip_final_snapshot        = var.skip_final_snapshot
  parameters                 = var.parameters
  cluster_parameters         = var.cluster_parameters
}

data "aws_caller_identity" "current" {}

module "ecr" {
  source   = "./modules/ecr"
  ecr_name = "${var.resource_prefix}-ecr"
}

module "eks" {
  source                   = "./modules/eks"
  cluster_name             = "${var.resource_prefix}-eks"
  subnet_ids               = module.vpc.private_subnet_ids
  cluster_version          = var.cluster_version
  instance_type            = var.node_instance_type
  node_count               = var.node_count
  cluster_role_arn         = var.cluster_role_arn
  node_role_arn            = var.node_role_arn
  public_access_cidrs      = var.public_access_cidrs
  permissions_boundary_arn = var.permissions_boundary_arn
  depends_on               = [module.vpc]
}

module "jenkins" {
  count  = var.enable_platform ? 1 : 0
  source = "./modules/jenkins"
  providers = {
    helm       = helm
    kubernetes = kubernetes
  }
  depends_on = [module.eks]
}

module "monitoring" {
  count      = var.enable_platform ? 1 : 0
  source     = "./modules/monitoring"
  providers  = { helm = helm }
  depends_on = [module.eks]
}

module "argo_cd" {
  count              = var.enable_platform ? 1 : 0
  source             = "./modules/argo_cd"
  gitops_repo_url    = var.gitops_repo_url
  enable_application = var.enable_application
  database_host      = module.rds.endpoint
  database_name      = var.database_name
  database_user      = var.master_username
  database_port      = module.rds.port
  providers = {
    helm       = helm
    kubernetes = kubernetes
  }
  depends_on = [module.eks, module.monitoring]
}

check "application_stage" {
  assert {
    condition     = !var.enable_application || var.enable_platform
    error_message = "Enable the platform before the application."
  }
}
