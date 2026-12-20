variable "bucket_name" {
  type        = string
  description = "Globally unique state bucket name."
}
variable "table_name" {
  type        = string
  description = "State lock table name."
}
variable "force_destroy" {
  type        = bool
  description = "Allow deletion of state bucket contents; use only for disposable training state."
  default     = false
}
