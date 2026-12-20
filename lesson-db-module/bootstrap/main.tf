# Separate local state prevents Terraform from deleting its live remote backend.
provider "aws" {
  region = var.aws_region
  default_tags {
    tags = { Project = "lesson-db-module", Owner = var.resource_prefix }
  }
}
data "aws_caller_identity" "current" {}
module "s3_backend" {
  source        = "../modules/s3-backend"
  bucket_name   = "${var.resource_prefix}-tfstate-${data.aws_caller_identity.current.account_id}"
  table_name    = "${var.resource_prefix}-terraform-locks"
  force_destroy = true # Dedicated training state only.
}
output "bucket_name" { value = module.s3_backend.bucket_name }
output "table_name" { value = module.s3_backend.table_name }
output "region" { value = var.aws_region }
