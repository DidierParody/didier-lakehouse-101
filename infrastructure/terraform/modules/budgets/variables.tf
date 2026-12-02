variable "name_prefix" {
  description = "<project>-<env>, prepended to every resource name"
  type        = string
}

variable "project" {
  description = "Value of the Project cost tag the budget filters on"
  type        = string
}

variable "environment" {
  description = "Value of the Environment cost tag the budget filters on"
  type        = string
}

variable "alert_email" {
  description = "Address the budget alerts are sent to"
  type        = string
}

variable "tags" {
  description = "Tags applied to every resource"
  type        = map(string)
}
