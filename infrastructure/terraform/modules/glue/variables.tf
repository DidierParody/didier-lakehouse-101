variable "name_prefix" {
  description = "<project>-<env>, prepended to every resource name"
  type        = string
}

variable "catalog_prefix" {
  description = "name_prefix with underscores, for catalog databases (Athena rejects hyphens)"
  type        = string
}

variable "scripts_bucket" {
  description = "Bucket holding job scripts under glue/jobs/"
  type        = string
}

variable "data_bucket" {
  description = "Bucket holding the landing/bronze/silver/gold layers"
  type        = string
}

variable "neon_jdbc_url" {
  description = "jdbc:postgresql://<host>:<port>/<dbname>?sslmode=require (validated in the root module)"
  type        = string
  sensitive   = true
}

variable "neon_secret" {
  description = "Secret with the Neon username/password: { arn, name }"
  type        = object({ arn = string, name = string })
}

variable "gcp_secret_arn" {
  description = "Google Cloud service account key secret"
  type        = string
}

variable "state_table" {
  description = "DynamoDB pipeline state table: { arn, name }"
  type        = object({ arn = string, name = string })
}

variable "tags" {
  description = "Tags applied to every resource"
  type        = map(string)
}
