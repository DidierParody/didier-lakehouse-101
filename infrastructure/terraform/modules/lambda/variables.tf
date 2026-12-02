variable "name_prefix" {
  description = "<project>-<env>, prepended to every resource name"
  type        = string
}

variable "data_bucket" {
  description = "Bucket whose landing/ the functions write to (and whose .xlsx uploads trigger xlsx_to_csv)"
  type        = string
}

variable "neon_secret_arn" {
  description = "Neon credentials secret"
  type        = string
}

variable "gcp_secret" {
  description = "Google Cloud service account key secret: { arn, name }"
  type        = object({ arn = string, name = string })
}

variable "state_table" {
  description = "DynamoDB pipeline state table: { arn, name }"
  type        = object({ arn = string, name = string })
}

variable "drive_folders" {
  description = "Google Drive folder IDs ingest_drive copies from"
  type        = object({ catalogos = string, lotes = string })
}

variable "tags" {
  description = "Tags applied to every resource"
  type        = map(string)
}
