# Single-table pipeline state:
#   RUN#<execution>        META                  PIPELINE_RUN  (GSI1: PIPELINE#<name> / <started_at>#RUN#<execution>)
#   RUN#<execution>        TASK#<SERVICE>#<TASK> TASK_RUN
#   SOURCE#GOOGLE_DRIVE    STATE#RETAIL_FILES    SOURCE_STATE  (ingest_drive's Drive changes cursor)
# status: PENDING | RUNNING | SUCCEEDED | FAILED | TIMED_OUT | ABORTED | SKIPPED
resource "aws_dynamodb_table" "pipeline_state" {
  name         = "${var.name_prefix}-pipeline-state-table"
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

  tags = var.tags
}
