output "neon_db" {
  value = { arn = aws_secretsmanager_secret.neon_db.arn, name = aws_secretsmanager_secret.neon_db.name }
}

output "gcp_service_account" {
  value = { arn = aws_secretsmanager_secret.gcp_service_account.arn, name = aws_secretsmanager_secret.gcp_service_account.name }
}
