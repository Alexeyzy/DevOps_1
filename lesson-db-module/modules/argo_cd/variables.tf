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
