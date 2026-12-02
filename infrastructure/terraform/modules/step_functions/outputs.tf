output "state_machine_arn" {
  description = "Lakehouse pipeline state machine"
  value       = aws_sfn_state_machine.lakehouse_pipeline.arn
}
