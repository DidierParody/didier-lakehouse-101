output "role_arn" {
  description = "Role the state machines run as"
  value       = aws_iam_role.step_functions.arn
}
