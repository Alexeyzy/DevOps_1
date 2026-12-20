# Bootstrap creates the bucket and DynamoDB table before initialization.
terraform {
  backend "s3" {
    key     = "lesson-db-module/terraform.tfstate"
    encrypt = true
  }
}
