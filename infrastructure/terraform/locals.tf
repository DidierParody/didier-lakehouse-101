data "aws_caller_identity" "current" {}

locals {
  project = "didier-lakehouse"

  # Naming convention: <project>-<env>-<component>. dev and prod share one AWS account,
  # so the environment is in every name. Glue/Athena catalog names can't hold hyphens.
  name_prefix    = "${local.project}-${var.environment}"
  catalog_prefix = replace(local.name_prefix, "-", "_")

  tags = {
    Project     = local.project
    Environment = var.environment
    Owner       = "Didier"
    ManagedBy   = "Terraform"
    Application = "retail-lakehouse"
  }

  alert_email = "torresparodisdidierjose@gmail.com"

  # S3 names are global: the account ID keeps them unique (same scheme as the state bucket)
  bucket_names = {
    scripts = "${local.name_prefix}-scripts-bucket-${data.aws_caller_identity.current.account_id}"
    data    = "${local.name_prefix}-data-bucket-${data.aws_caller_identity.current.account_id}"
  }

  # Folder prefixes to create inside each bucket
  bucket_folders = {
    scripts = ["glue/jobs/", "athena/queries/"]
    data    = ["landing/", "bronze/", "silver/", "gold/", "athena-results/"]
  }

  drive_folders = {
    catalogos = "1b2pz1ZpTnRIhNrsV71wP0T2vb1VCYArx"
    lotes     = "1P7l_psfG4ENprzr3sQYVVJLjbaSLxmC9"
  }
}
