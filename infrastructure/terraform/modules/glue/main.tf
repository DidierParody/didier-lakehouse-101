locals {
  layers = ["landing", "bronze", "silver", "gold"]
  # Keys are the script names in s3://<scripts>/glue/jobs/<key>.py
  jobs = ["extract_neon", "to_bronze", "to_silver", "to_gold", "load_serving"]

  # Extra arguments per job, on top of the shared ones.
  # extract_neon reads the neon connection by API instead of attaching it: an attached JDBC
  # connection must sit in a VPC, and reaching Neon from a VPC needs a NAT gateway (~32 USD/month).
  job_arguments = {
    extract_neon = {
      "--neon_connection" = aws_glue_connection.neon.name
      "--data_bucket"     = var.data_bucket
      "--schema"          = "retail"
      "--state_table"     = var.state_table.name
      # Driver uploaded by CI (scripts/package.sh); user jars first so it wins over any bundled one
      "--extra-jars"      = "s3://${var.scripts_bucket}/glue/jars/postgresql.jar"
      "--user-jars-first" = "true"
    }
  }
}

# JDBC connection for extract_neon; Glue reads username/password from the secret
resource "aws_glue_connection" "neon" {
  name            = "${var.name_prefix}-neon-connection"
  connection_type = "JDBC"

  connection_properties = {
    JDBC_CONNECTION_URL = var.neon_jdbc_url
    JDBC_ENFORCE_SSL    = "true"
    SECRET_ID           = var.neon_secret.name
  }

  tags = var.tags
}

resource "aws_glue_catalog_database" "layer" {
  for_each = toset(local.layers)

  name = "${var.catalog_prefix}_${each.key}"
  tags = var.tags
}

resource "aws_glue_crawler" "layer" {
  for_each = toset(local.layers)

  name          = "${var.name_prefix}-${each.key}-crawler"
  role          = aws_iam_role.glue.arn
  database_name = aws_glue_catalog_database.layer[each.key].name

  s3_target {
    path = "s3://${var.data_bucket}/${each.key}/"
  }

  tags = var.tags
}

resource "aws_glue_job" "job" {
  for_each = toset(local.jobs)

  name              = "${var.name_prefix}-${replace(each.key, "_", "-")}-job"
  role_arn          = aws_iam_role.glue.arn
  glue_version      = "6.0"
  worker_type       = "G.1X"
  number_of_workers = 2
  max_retries       = 0 # retried by Step Functions: a .sync task only follows the first Glue run
  timeout           = 60

  command {
    script_location = "s3://${var.scripts_bucket}/glue/jobs/${each.key}.py"
    python_version  = "3"
  }

  execution_property {
    max_concurrent_runs = 1
  }

  default_arguments = merge({
    "--enable-metrics"                   = "true"
    "--enable-observability-metrics"     = "true"
    "--enable-continuous-cloudwatch-log" = "true"
    "--enable-job-insights"              = "true"
  }, lookup(local.job_arguments, each.key, {}))

  tags = var.tags
}
