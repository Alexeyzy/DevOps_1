variable "identifier" {
  type        = string
  description = "Unique identifier for this database and its shared resources."
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,38}[a-z0-9]$", var.identifier)) && !strcontains(var.identifier, "--")
    error_message = "Use 2-40 lowercase letters, digits and single hyphens; start with a letter."
  }
}

variable "vpc_id" {
  type        = string
  description = "VPC where the database security group will be created."
}

variable "subnet_ids" {
  type        = list(string)
  description = "Private subnet IDs spanning at least two availability zones."
  validation {
    condition     = length(var.subnet_ids) >= 2 && length(distinct(var.subnet_ids)) == length(var.subnet_ids)
    error_message = "Provide at least two distinct subnet IDs."
  }
}

variable "use_aurora" {
  type        = bool
  description = "Create Aurora instead of a standalone RDS instance."
  default     = false
}

variable "engine" {
  type        = string
  description = "Database engine: postgres, mysql, aurora-postgresql or aurora-mysql."
  default     = "postgres"
  validation {
    condition     = contains(["postgres", "mysql", "aurora-postgresql", "aurora-mysql"], var.engine)
    error_message = "Choose PostgreSQL or MySQL (Aurora names are also accepted)."
  }
}

variable "engine_version" {
  type        = string
  description = "Exact AWS engine version; null selects an AWS default."
  default     = null
}

variable "instance_class" {
  type        = string
  description = "DB class. Null selects db.t3.micro for RDS or db.t3.medium for Aurora."
  default     = null
}

variable "multi_az" {
  type        = bool
  description = "RDS standby or Aurora reader in another availability zone."
  default     = false
}

variable "allowed_cidrs" {
  type        = list(string)
  description = "Explicit IPv4 CIDRs permitted to connect to the database."
  default     = []
  validation {
    condition     = alltrue([for c in var.allowed_cidrs : try(cidrnetmask(c) != "0.0.0.0", false)])
    error_message = "Provide valid IPv4 CIDRs, not unrestricted public access."
  }
}

variable "allowed_security_group_ids" {
  type        = list(string)
  description = "Client security group IDs allowed to reach the database."
  default     = []
}

variable "database_name" {
  type        = string
  description = "Initial database name."
  default     = "devopsdb"
  validation {
    condition     = can(regex("^[A-Za-z][A-Za-z0-9]{0,62}$", var.database_name))
    error_message = "Use 1-63 alphanumeric characters beginning with a letter."
  }
}

variable "master_username" {
  type        = string
  description = "Administrative database username."
  default     = "dbadmin"
}

variable "master_password" {
  type        = string
  description = "Optional existing password; null delegates password management to AWS Secrets Manager."
  default     = null
  sensitive   = true
  validation {
    condition     = var.master_password == null ? true : (length(var.master_password) >= 12 && length(var.master_password) <= 41 && !can(regex("[ /@\" ]", var.master_password)))
    error_message = "Supply a 12-41 character password without spaces, slash, at sign or double quotes, or null."
  }
}

variable "allocated_storage" {
  type        = number
  description = "Allocated RDS storage in GiB; ignored for Aurora."
  default     = 20
  validation {
    condition     = var.allocated_storage >= 20 && floor(var.allocated_storage) == var.allocated_storage
    error_message = "Storage must be an integer of at least 20 GiB."
  }
}

variable "backup_retention_period" {
  type        = number
  description = "Retention of automated backups in days."
  default     = 7
  validation {
    condition     = var.backup_retention_period >= 1 && var.backup_retention_period <= 35 && floor(var.backup_retention_period) == var.backup_retention_period
    error_message = "Use an integer backup retention of 1 to 35 days."
  }
}

variable "deletion_protection" {
  type        = bool
  description = "Prevent accidental deletion of the database."
  default     = true
}

variable "skip_final_snapshot" {
  type        = bool
  description = "Omit the final database snapshot on destruction."
  default     = false
}

variable "parameters" {
  type        = map(object({ value = string, apply_method = optional(string, "immediate") }))
  description = "Extra or overridden engine-specific instance parameters."
  default     = {}
}

variable "cluster_parameters" {
  type        = map(object({ value = string, apply_method = optional(string, "immediate") }))
  description = "Additional Aurora cluster-level parameters; ignored for RDS."
  default     = {}
}

