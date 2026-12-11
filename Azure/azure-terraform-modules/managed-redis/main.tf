resource "random_string" "suffix" {
  length  = 6
  special = false
  upper   = false
}

# Azure Cache for Redis no longer accepts new caches; Managed Redis replaces it
resource "azurerm_managed_redis" "service" {
  name                      = "${var.RG_NAME}-mdss-redis-${random_string.suffix.result}"
  resource_group_name       = var.RG_NAME
  location                  = var.MD_REGION
  sku_name                  = var.MDSS_REDIS_SKU_NAME
  high_availability_enabled = var.MDSS_REDIS_HIGH_AVAILABILITY
  public_network_access     = "Disabled"

  default_database {
    clustering_policy                  = "NoCluster"
    eviction_policy                    = "NoEviction"
    client_protocol                    = "Encrypted"
    access_keys_authentication_enabled = true
  }
}

resource "azurerm_private_dns_zone" "redis" {
  name                = "privatelink.redis.azure.net"
  resource_group_name = var.RG_NAME
}

resource "azurerm_private_dns_zone_virtual_network_link" "redis" {
  name                  = "${var.RG_NAME}-mdss-redis-link"
  resource_group_name   = var.RG_NAME
  private_dns_zone_name = azurerm_private_dns_zone.redis.name
  virtual_network_id    = var.VNET_ID
}

resource "azurerm_private_endpoint" "redis" {
  name                = "${var.RG_NAME}-mdss-redis-pe"
  location            = var.MD_REGION
  resource_group_name = var.RG_NAME
  subnet_id           = var.SUBNET_ID

  private_service_connection {
    name                           = "${var.RG_NAME}-mdss-redis-psc"
    private_connection_resource_id = azurerm_managed_redis.service.id
    subresource_names              = ["redisEnterprise"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "redis"
    private_dns_zone_ids = [azurerm_private_dns_zone.redis.id]
  }
}
