resource "random_password" "postgres_password" {
  length  = 32
  special = false
}

resource "random_string" "suffix" {
  length  = 6
  special = false
  upper   = false
}

locals {
  username = "mdssadmin"
}

resource "azurerm_private_dns_zone" "postgres" {
  name                = "${var.RG_NAME}-mdss.private.postgres.database.azure.com"
  resource_group_name = var.RG_NAME
}

resource "azurerm_private_dns_zone_virtual_network_link" "postgres" {
  name                  = "${var.RG_NAME}-mdss-postgres-link"
  resource_group_name   = var.RG_NAME
  private_dns_zone_name = azurerm_private_dns_zone.postgres.name
  virtual_network_id    = var.VNET_ID
}

# Server names are global in Azure, hence the random suffix
resource "azurerm_postgresql_flexible_server" "service" {
  name                          = "${var.RG_NAME}-mdss-pg-${random_string.suffix.result}"
  resource_group_name           = var.RG_NAME
  location                      = var.MD_REGION
  version                       = var.MDSS_POSTGRES_VERSION
  sku_name                      = var.MDSS_POSTGRES_SKU_NAME
  storage_mb                    = var.MDSS_POSTGRES_STORAGE_MB
  delegated_subnet_id           = var.SUBNET_ID
  private_dns_zone_id           = azurerm_private_dns_zone.postgres.id
  public_network_access_enabled = false
  administrator_login           = local.username
  administrator_password        = random_password.postgres_password.result

  lifecycle {
    ignore_changes = [zone]
  }

  depends_on = [azurerm_private_dns_zone_virtual_network_link.postgres]
}

# Extensions MDSS creates in its database
resource "azurerm_postgresql_flexible_server_configuration" "extensions" {
  name      = "azure.extensions"
  server_id = azurerm_postgresql_flexible_server.service.id
  value     = "PG_TRGM,DBLINK,BTREE_GIN"
}

resource "azurerm_postgresql_flexible_server_database" "mdss" {
  name      = "MDSS"
  server_id = azurerm_postgresql_flexible_server.service.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}
