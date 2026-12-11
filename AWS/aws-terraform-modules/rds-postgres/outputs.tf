output "postgres_secret_arn" {
  description = "The ARN of the PostgreSQL secret in Secrets Manager."
  value       = aws_secretsmanager_secret.postgres_secret.arn
}

output "postgres_endpoint" {
  value = aws_db_instance.service.address
}
