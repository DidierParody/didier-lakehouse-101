output "scripts_bucket" {
  description = "Bucket the CI pipeline uploads Glue scripts to"
  value       = module.s3.bucket_names.scripts
}

output "state_machine_arn" {
  description = "Start a pipeline run with: aws stepfunctions start-execution --state-machine-arn <this>"
  value       = module.step_functions.state_machine_arn
}
