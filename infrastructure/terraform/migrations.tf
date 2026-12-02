# One-time refactor into per-service modules and <project>-<env>-<component> names.
# Delete this file once both dev and prod have applied it.

# Same physical resources, new addresses
moved {
  from = aws_budgets_budget.budget_alerts
  to   = module.budgets.aws_budgets_budget.monthly
}

moved {
  from = aws_secretsmanager_secret.neon_db
  to   = module.secrets.aws_secretsmanager_secret.neon_db
}

moved {
  from = aws_secretsmanager_secret_version.neon_db
  to   = module.secrets.aws_secretsmanager_secret_version.neon_db
}

moved {
  from = aws_secretsmanager_secret.gcp_service_account
  to   = module.secrets.aws_secretsmanager_secret.gcp_service_account
}

moved {
  from = aws_secretsmanager_secret_version.gcp_service_account
  to   = module.secrets.aws_secretsmanager_secret_version.gcp_service_account
}

# Old data stores (bucket-*-<hex>, lakehouse-pipeline-state-<env>) hold data: Terraform forgets
# them instead of deleting them. Copy their data to the renamed ones, then delete them by hand.
removed {
  from = aws_dynamodb_table.pipeline_state
  lifecycle {
    destroy = false
  }
}

removed {
  from = module.s3.aws_s3_bucket.scripts
  lifecycle {
    destroy = false
  }
}

removed {
  from = module.s3.aws_s3_bucket.lakehouse
  lifecycle {
    destroy = false
  }
}

removed {
  from = module.s3.aws_s3_bucket_public_access_block.this
  lifecycle {
    destroy = false
  }
}

removed {
  from = module.s3.aws_s3_bucket_versioning.scripts
  lifecycle {
    destroy = false
  }
}

removed {
  from = module.s3.aws_s3_bucket_versioning.lakehouse
  lifecycle {
    destroy = false
  }
}

removed {
  from = module.s3.aws_s3_bucket_lifecycle_configuration.scripts
  lifecycle {
    destroy = false
  }
}

removed {
  from = module.s3.aws_s3_bucket_lifecycle_configuration.lakehouse
  lifecycle {
    destroy = false
  }
}

removed {
  from = module.s3.aws_s3_object.folders
  lifecycle {
    destroy = false
  }
}
