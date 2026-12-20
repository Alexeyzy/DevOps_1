provider "aws" {
  region = var.aws_region
  default_tags {
    tags = {
      Project = "lesson-db-module"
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
  enable_nat_gateway = false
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
  allowed_security_group_ids = var.allowed_security_group_ids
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
