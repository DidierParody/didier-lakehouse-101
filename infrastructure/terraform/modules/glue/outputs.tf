output "jobs" {
  description = "Glue jobs keyed by script name: { name, arn }"
  value       = { for k, job in aws_glue_job.job : k => { name = job.name, arn = job.arn } }
}
