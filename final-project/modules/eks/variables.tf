variable "cluster_name" { type = string }
variable "subnet_ids" { type = list(string) }
variable "cluster_version" { type = string }
variable "instance_type" { type = string }
variable "cluster_role_arn" { type = string }
variable "node_role_arn" { type = string }
variable "public_access_cidrs" { type = list(string) }

variable "permissions_boundary_arn" {
  type    = string
  default = ""
}

variable "node_count" {
  type    = number
  default = 2
}
