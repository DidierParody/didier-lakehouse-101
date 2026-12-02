module "s3" {
  source = "./modules/s3"

  bucket_names   = local.bucket_names
  bucket_folders = local.bucket_folders
  tags           = local.tags
}

module "secrets" {
  source = "./modules/secrets"

  project                 = local.project
  environment             = var.environment
  neon_db_credentials     = var.neon_db_credentials
  gcp_service_account_key = var.gcp_service_account_key
  tags                    = local.tags
}

module "dynamodb" {
  source = "./modules/dynamodb"

  name_prefix = local.name_prefix
  tags        = local.tags
}

module "glue" {
  source = "./modules/glue"

  name_prefix    = local.name_prefix
  catalog_prefix = local.catalog_prefix
  scripts_bucket = module.s3.bucket_names.scripts
  data_bucket    = module.s3.bucket_names.data
  neon_jdbc_url  = var.neon_jdbc_url
  neon_secret    = module.secrets.neon_db
  gcp_secret_arn = module.secrets.gcp_service_account.arn
  state_table    = module.dynamodb.table
  tags           = local.tags
}

module "lambda" {
  source = "./modules/lambda"

  name_prefix     = local.name_prefix
  data_bucket     = module.s3.bucket_names.data
  neon_secret_arn = module.secrets.neon_db.arn
  gcp_secret      = module.secrets.gcp_service_account
  state_table     = module.dynamodb.table
  drive_folders   = local.drive_folders
  tags            = local.tags
}

module "step_functions" {
  source = "./modules/step_functions"

  name_prefix      = local.name_prefix
  environment      = var.environment
  glue_jobs        = module.glue.jobs
  ingest_drive_arn = module.lambda.ingest_drive.arn
  ingest_drive_log = module.lambda.ingest_drive.log_group
  state_table      = module.dynamodb.table
  tags             = local.tags
}

module "athena" {
  source = "./modules/athena"

  name_prefix     = local.name_prefix
  output_location = "s3://${module.s3.bucket_names.data}/athena-results/"
  tags            = local.tags
}

module "budgets" {
  source = "./modules/budgets"

  name_prefix = local.name_prefix
  project     = local.project
  environment = var.environment
  alert_email = local.alert_email
  tags        = local.tags
}
