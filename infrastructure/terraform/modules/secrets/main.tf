# Path-style names (<project>/<env>/<name>) are the Secrets Manager convention; the PR plan reads neon-db by this name
resource "aws_secretsmanager_secret" "neon_db" {
  name        = "${var.project}/${var.environment}/neon-db"
  description = "Neon Postgres credentials for the ${var.environment} lakehouse"

  tags = var.tags
}

resource "aws_secretsmanager_secret_version" "neon_db" {
  secret_id = aws_secretsmanager_secret.neon_db.id
  # "{}" only lets PR plans (no secret) pass; CI apply always sends the real value
  secret_string_wo         = coalesce(var.neon_db_credentials, "{}")
  secret_string_wo_version = 2 # bump to push a changed NEON_DB_CREDENTIALS
}

resource "aws_secretsmanager_secret" "gcp_service_account" {
  name        = "${var.project}/${var.environment}/gcp-service-account"
  description = "Google Cloud service account key for the ${var.environment} lakehouse"

  tags = var.tags
}

resource "aws_secretsmanager_secret_version" "gcp_service_account" {
  secret_id = aws_secretsmanager_secret.gcp_service_account.id
  # "{}" only lets PR plans (no secret) pass; CI apply always sends the real value
  secret_string_wo         = coalesce(var.gcp_service_account_key, "{}")
  secret_string_wo_version = 1 # bump to push a changed GCP_SERVICE_ACCOUNT_KEY
}
