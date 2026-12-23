variable "namespace" {
  type    = string
  default = "argocd"
}

variable "chart_version" {
  type    = string
  default = "10.20.4"
}

variable "gitops_repo_url" {
  type = string
}

variable "enable_application" {
  type    = bool
  default = false
}

variable "gitops_revision" {
  type    = string
  default = "final-project"
}
variable "app_namespace" {
  type    = string
  default = "final-project"
}
variable "database_host" { type = string }
variable "database_name" { type = string }
variable "database_user" { type = string }
variable "database_port" { type = number }
