variable "name_prefix" {
  description = "<project>-<env>, prepended to every resource name"
  type        = string
}

variable "environment" {
  description = "dev or prod, written to each PIPELINE_RUN item"
  type        = string
}

variable "glue_jobs" {
  description = "Glue jobs the pipeline may run, keyed by script name: { name, arn }"
  type        = map(object({ name = string, arn = string }))
}

variable "ingest_drive_arn" {
  description = "ingest_drive Lambda the pipeline invokes"
  type        = string
}

variable "ingest_drive_log" {
  description = "ingest_drive's CloudWatch log group, recorded on its failed TASK_RUN items"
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
