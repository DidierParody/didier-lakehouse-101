data "aws_caller_identity" "current" {}

# Trust policy: only Step Functions in this account can assume the role (blocks confused deputy)
data "aws_iam_policy_document" "assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["states.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

data "aws_iam_policy_document" "pipeline" {
  # Get/BatchStop are what the .sync integration polls and cancels with
  statement {
    sid       = "RunGlueJobs"
    effect    = "Allow"
    actions   = ["glue:StartJobRun", "glue:GetJobRun", "glue:GetJobRuns", "glue:BatchStopJobRun"]
    resources = [for job in values(var.glue_jobs) : job.arn]
  }

  statement {
    sid       = "InvokeIngestDrive"
    effect    = "Allow"
    actions   = ["lambda:InvokeFunction"]
    resources = [var.ingest_drive_arn, "${var.ingest_drive_arn}:*"]
  }

  # PIPELINE_RUN and TASK_RUN items
  statement {
    sid       = "PipelineStateItems"
    effect    = "Allow"
    actions   = ["dynamodb:PutItem", "dynamodb:GetItem", "dynamodb:UpdateItem"]
    resources = [var.state_table.arn]
  }
}

# IAM names are account-wide and dev/prod share one account: the prefix carries the environment
resource "aws_iam_role" "step_functions" {
  name               = "${var.name_prefix}-sfn-role"
  assume_role_policy = data.aws_iam_policy_document.assume_role.json

  tags = var.tags
}

resource "aws_iam_role_policy" "pipeline" {
  name   = "${var.name_prefix}-sfn-policy"
  role   = aws_iam_role.step_functions.id
  policy = data.aws_iam_policy_document.pipeline.json
}
