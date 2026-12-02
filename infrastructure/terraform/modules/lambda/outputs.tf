output "ingest_drive" {
  description = "Function the pipeline invokes: { arn, log_group }"
  value = {
    arn       = aws_lambda_function.ingest_drive.arn
    log_group = "/aws/lambda/${aws_lambda_function.ingest_drive.function_name}"
  }
}
