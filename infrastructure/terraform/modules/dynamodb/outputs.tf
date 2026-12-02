output "table" {
  description = "Pipeline state table (Lambda, Glue and Step Functions read and write it)"
  value       = { arn = aws_dynamodb_table.pipeline_state.arn, name = aws_dynamodb_table.pipeline_state.name }
}
