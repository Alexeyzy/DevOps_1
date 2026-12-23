# Bootstrap creates the bucket and DynamoDB table before initialization.
terraform {
  backend "s3" {
    key     = "final-project/terraform.tfstate"
    encrypt = true
  }
}
