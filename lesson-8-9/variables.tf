variable "aws_region" {
  description = "AWS region allowed by the course account."
  type        = string
  default     = "us-east-1"
}

variable "resource_prefix" {
  description = "Unique resource prefix permitted by the course account."
  type        = string
  default     = "alexeyzy-lesson-8-9"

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


variable "cluster_version" {
  type    = string
  default = "1.35"
}

variable "instance_type" {
  type    = string
  default = "t3.medium"
}

variable "cluster_role_arn" {
  description = "Existing course-approved EKS cluster role ARN, or empty to create one."
  type        = string
  default     = ""
}

variable "node_role_arn" {
  description = "Existing course-approved EC2 worker role ARN, or empty to create one."
  type        = string
  default     = ""
}

variable "public_access_cidrs" {
  description = "EKS API network allowlist; narrow to approved client egress CIDRs when possible. IAM authentication remains required."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "permissions_boundary_arn" {
  description = "IAM permissions boundary for the GoIT account"
  type        = string
  default     = ""
}

variable "enable_platform" {
  type    = bool
  default = false
}

variable "enable_application" {
  type    = bool
  default = false
}

variable "kubeconfig_path" {
  type    = string
  default = "~/.kube/lesson-8-9"
}

variable "gitops_repo_url" {
  type    = string
  default = "https://github.com/Alexeyzy/DevOps_1_gitops.git"
}
