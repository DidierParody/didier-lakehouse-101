variable "bucket_names" {
  description = "Bucket names keyed by role: scripts, data"
  type        = object({ scripts = string, data = string })
}

variable "bucket_folders" {
  description = "Folder prefixes to create, keyed by bucket role"
  type        = map(list(string))
}

variable "tags" {
  description = "Tags applied to every resource"
  type        = map(string)
}
