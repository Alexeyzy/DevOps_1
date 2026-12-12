provider "aws" {
  region = var.aws_region

  default_tags {
    tags = merge({
      Project = "lesson-5"
      Owner   = var.resource_prefix
    }, var.extra_tags)
  }
}

data "aws_caller_identity" "current" {}

module "s3_backend" {
  source      = "./modules/s3-backend"
  bucket_name = "${var.resource_prefix}-tfstate-${data.aws_caller_identity.current.account_id}"
  table_name  = "${var.resource_prefix}-terraform-locks"
}

module "vpc" {
  source             = "./modules/vpc"
  vpc_cidr_block     = "10.0.0.0/16"
  public_subnets     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  private_subnets    = ["10.0.4.0/24", "10.0.5.0/24", "10.0.6.0/24"]
  availability_zones = var.availability_zones
  vpc_name           = "${var.resource_prefix}-vpc"
}

module "ecr" {
  source         = "./modules/ecr"
  ecr_name       = "${var.resource_prefix}-ecr"
  scan_on_push   = true
  pull_principal = var.ecr_pull_principal
}
