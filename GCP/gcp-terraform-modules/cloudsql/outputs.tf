output "postgres_host" {
  value = google_sql_database_instance.service.private_ip_address
}
output "postgres_password" {
  value     = random_password.postgres_password.result
  sensitive = true
}
output "postgresql_url" {
  value     = "Host=${google_sql_database_instance.service.private_ip_address};Port=5432;Username=${local.username};Password=${random_password.postgres_password.result};Database=MDSS;Timeout=60;CommandTimeout=60"
  sensitive = true
}
