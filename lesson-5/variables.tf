variable "aws_region" {
  description = "AWS region allowed by the course account."
  type        = string
  default     = "us-east-1"
}

variable "resource_prefix" {
  description = "Unique resource prefix permitted by the course account."
  type        = string
  default     = "alexeyzy-lesson-5"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,33}[a-z0-9]$", var.resource_prefix))
    error_message = "Use 3-35 lowercase letters, digits or hyphens; start and end with a letter or digit."
  }
}

variable "availability_zones" {
  description = "Three allowed availability zones in aws_region."
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b", "us-east-1c"]

  validation {
    condition     = length(var.availability_zones) == 3 && length(distinct(var.availability_zones)) == 3
    error_message = "Specify exactly three different availability zones."
  }
}

variable "extra_tags" {
  description = "Additional mandatory tags from the corporate AWS account instructions."
  type        = map(string)
  default     = {}
}

variable "ecr_pull_principal" {
  description = "Optional exact IAM user or role ARN allowed to pull images. Empty means no additional grant."
  type        = string
  default     = ""
}
