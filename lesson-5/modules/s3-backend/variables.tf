variable "bucket_name" {
  description = "Globally unique name of the Terraform state bucket."
  type        = string
}

variable "table_name" {
  description = "DynamoDB state-lock table name."
  type        = string
}
