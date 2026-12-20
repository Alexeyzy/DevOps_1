variable "aws_region" {
  type        = string
  description = "Region for the backend."
  default     = "us-east-1"
}
variable "resource_prefix" {
  type        = string
  description = "Use the same unique prefix as the example root."
  default     = "alexeyzy-lesson-db-module"
}
