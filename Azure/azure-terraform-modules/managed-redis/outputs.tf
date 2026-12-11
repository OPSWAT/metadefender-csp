output "redis_host" {
  value = azurerm_managed_redis.service.hostname
}
output "redis_port" {
  value = azurerm_managed_redis.service.default_database[0].port
}
output "redis_uri" {
  value     = "${azurerm_managed_redis.service.hostname}:${azurerm_managed_redis.service.default_database[0].port},password=${azurerm_managed_redis.service.default_database[0].primary_access_key},ssl=True,abortConnect=False,syncTimeout=10000"
  sensitive = true
}
