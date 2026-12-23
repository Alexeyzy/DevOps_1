variable "vpc_name" {
  type        = string
  description = "Name of the VPC."
}
variable "vpc_cidr_block" {
  type        = string
  description = "CIDR of the VPC."
}
variable "public_subnets" {
  type        = list(string)
  description = "CIDRs of public subnets."
}
variable "private_subnets" {
  type        = list(string)
  description = "CIDRs of private subnets."
}
variable "availability_zones" {
  type        = list(string)
  description = "AZs corresponding to the subnet CIDRs."
}
variable "enable_nat_gateway" {
  type        = bool
  description = "Create a billable NAT gateway only when private internet access is needed."
  default     = false
}
