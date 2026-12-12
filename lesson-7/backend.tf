# Values for bucket, region and dynamodb_table are supplied via backend.hcl.
# The backend resources must exist before initializing this backend.
terraform {
  backend "s3" {
    key     = "lesson-7/terraform.tfstate"
    encrypt = true
  }
}
