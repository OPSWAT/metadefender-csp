output "onboarding_secret_arn" {
  description = "The ARN of the first-time setup secret in Secrets Manager."
  value       = aws_secretsmanager_secret.onboarding_secret.arn
}

output "admin_password" {
  value     = random_password.admin_password.result
  sensitive = true
}
