resource "aws_sfn_state_machine" "lakehouse_pipeline" {
  name     = "${var.name_prefix}-pipeline-sfn"
  role_arn = aws_iam_role.step_functions.arn
  definition = templatefile("${path.root}/../../orchestration/step-functions/definitions/lakehouse_pipeline.asl.json", {
    environment      = var.environment
    ingest_drive_arn = var.ingest_drive_arn
    ingest_drive_log = var.ingest_drive_log
    extract_neon_job = var.glue_jobs.extract_neon.name
    state_table      = var.state_table.name
  })

  tags = var.tags

  # Step Functions checks the role's permissions on create, so grant them first
  depends_on = [aws_iam_role_policy.pipeline]
}
