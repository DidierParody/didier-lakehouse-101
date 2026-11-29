output "scripts_bucket" {
  description = "Bucket the CI pipeline uploads Glue scripts and Lambda zips to"
  value       = module.s3.bucket_names.scripts
}
