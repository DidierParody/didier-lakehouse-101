resource "aws_athena_workgroup" "lakehouse" {
  name          = "${var.name_prefix}-athena-workgroup"
  state         = "ENABLED"
  force_destroy = true # destroy even when saved queries exist

  configuration {
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = true
    bytes_scanned_cutoff_per_query     = 1073741824 # 1 GiB per query

    result_configuration {
      output_location = var.output_location

      encryption_configuration {
        encryption_option = "SSE_S3"
      }
    }
  }

  tags = var.tags
}
