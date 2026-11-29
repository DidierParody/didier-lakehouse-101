# Single-table pipeline state:
#   RUN#<execution>        META                  PIPELINE_RUN  (GSI1: PIPELINE#<name> / <started_at>#RUN#<execution>)
#   RUN#<execution>        TASK#<SERVICE>#<TASK> TASK_RUN
#   SOURCE#GOOGLE_DRIVE    STATE#RETAIL_FILES    SOURCE_STATE  (ingest_drive's Drive changes cursor)
# status: PENDING | RUNNING | SUCCEEDED | FAILED | TIMED_OUT | ABORTED | SKIPPED
resource "aws_dynamodb_table" "pipeline_state" {
  name         = "lakehouse-pipeline-state-${var.environment}"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "PK"
  range_key    = "SK"

  attribute {
    name = "PK"
    type = "S"
  }

  attribute {
    name = "SK"
    type = "S"
  }

  attribute {
    name = "GSI1PK"
    type = "S"
  }

  attribute {
    name = "GSI1SK"
    type = "S"
  }

  global_secondary_index {
    name            = "GSI1"
    projection_type = "ALL"

    key_schema {
      attribute_name = "GSI1PK"
      key_type       = "HASH"
    }

    key_schema {
      attribute_name = "GSI1SK"
      key_type       = "RANGE"
    }
  }

  tags = local.tags
}

# ingest_drive reads/writes its cursor; extract_neon records its TASK_RUN (one policy, same table)
data "aws_iam_policy_document" "pipeline_state_access" {
  statement {
    effect    = "Allow"
    actions   = ["dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:UpdateItem"]
    resources = [aws_dynamodb_table.pipeline_state.arn]
  }
}

resource "aws_iam_policy" "pipeline_state_access" {
  name   = "pipeline-state-access-${var.environment}"
  policy = data.aws_iam_policy_document.pipeline_state_access.json

  tags = local.tags
}

resource "aws_iam_role_policy_attachment" "lambda_pipeline_state" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = aws_iam_policy.pipeline_state_access.arn
}

resource "aws_iam_role_policy_attachment" "glue_pipeline_state" {
  role       = aws_iam_role.glue_role.name
  policy_arn = aws_iam_policy.pipeline_state_access.arn
}
