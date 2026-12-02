variable "name_prefix" {
  description = "<project>-<env>, prepended to every resource name"
  type        = string
}

variable "output_location" {
  description = "s3:// prefix for query results (expired by the data bucket lifecycle)"
  type        = string
}

variable "tags" {
  description = "Tags applied to every resource"
  type        = map(string)
}
