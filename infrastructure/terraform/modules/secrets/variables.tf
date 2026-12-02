variable "project" {
  description = "Project name, first segment of the secret names"
  type        = string
}

variable "environment" {
  description = "dev or prod"
  type        = string
}

# Validated in the root module; ephemeral + write-only, so never stored in plan or state
variable "neon_db_credentials" {
  description = "Neon credentials JSON, or null in PR plans"
  type        = string
  default     = null
  sensitive   = true
  ephemeral   = true
}

variable "gcp_service_account_key" {
  description = "Google Cloud service account key JSON, or null in PR plans"
  type        = string
  default     = null
  sensitive   = true
  ephemeral   = true
}

variable "tags" {
  description = "Tags applied to every resource"
  type        = map(string)
}
