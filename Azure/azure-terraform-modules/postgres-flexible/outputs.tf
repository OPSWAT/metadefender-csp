output "postgres_host" {
  value = azurerm_postgresql_flexible_server.service.fqdn
}
output "postgres_password" {
  value     = random_password.postgres_password.result
  sensitive = true
}
output "postgresql_url" {
  value     = "\"Host=${azurerm_postgresql_flexible_server.service.fqdn};Port=5432;Username=${local.username};Password=${random_password.postgres_password.result};Database=MDSS;Timeout=60;CommandTimeout=60;SSL Mode=Require\""
  sensitive = true
}
