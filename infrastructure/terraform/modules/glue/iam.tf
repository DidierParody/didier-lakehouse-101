data "aws_region" "current" {}

# Trust policy: only the AWS Glue service can assume the role
data "aws_iam_policy_document" "assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["glue.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "glue" {
  statement {
    sid       = "ListBuckets"
    effect    = "Allow"
    actions   = ["s3:ListBucket", "s3:GetBucketLocation"]
    resources = ["arn:aws:s3:::${var.scripts_bucket}", "arn:aws:s3:::${var.data_bucket}"]
  }

  statement {
    sid       = "ReadScripts"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["arn:aws:s3:::${var.scripts_bucket}/*"]
  }

  statement {
    sid       = "ReadWriteLakehouse"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["arn:aws:s3:::${var.data_bucket}/*"]
  }

  statement {
    sid       = "ReadProjectSecrets"
    effect    = "Allow"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [var.neon_secret.arn, var.gcp_secret_arn]
  }

  # extract_neon reads the connection by API; Glue checks GetConnection against the catalog too
  statement {
    sid     = "GetNeonConnection"
    effect  = "Allow"
    actions = ["glue:GetConnection"]
    resources = [
      "arn:aws:glue:${data.aws_region.current.region}:${aws_glue_connection.neon.catalog_id}:catalog",
      aws_glue_connection.neon.arn,
    ]
  }

  # extract_neon records its TASK_RUN
  statement {
    sid       = "PipelineStateItems"
    effect    = "Allow"
    actions   = ["dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:UpdateItem"]
    resources = [var.state_table.arn]
  }
}

# IAM names are account-wide and dev/prod share one account: the prefix carries the environment
resource "aws_iam_role" "glue" {
  name               = "${var.name_prefix}-glue-role"
  assume_role_policy = data.aws_iam_policy_document.assume_role.json

  tags = var.tags
}

resource "aws_iam_role_policy" "glue" {
  name   = "${var.name_prefix}-glue-policy"
  role   = aws_iam_role.glue.id
  policy = data.aws_iam_policy_document.glue.json
}

# AWS managed policy: Glue catalog, CloudWatch logs, etc.
resource "aws_iam_role_policy_attachment" "glue_service_role" {
  role       = aws_iam_role.glue.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSGlueServiceRole"
}
