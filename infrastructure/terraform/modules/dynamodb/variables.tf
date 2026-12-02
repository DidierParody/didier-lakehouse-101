variable "name_prefix" {
  description = "<project>-<env>, prepended to every resource name"
  type        = string
}

variable "tags" {
  description = "Tags applied to every resource"
  type        = map(string)
}
