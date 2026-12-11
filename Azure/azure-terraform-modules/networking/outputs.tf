output "PRIV_SUBNET_ID" {
  value = azurerm_subnet.subnet_priv.id
}
output "FUNC_SUBNET_ID" {
  value = var.LICENSE_AUTOMATION_FUNCTION ? azurerm_subnet.function_subnet[0].id : ""
}
output "APPGW_SUBNET_ID" {
  value = azurerm_subnet.subnet_appgw.id
}
output "NSG_ID" {
  value = azurerm_network_security_group.allow_core_icap_mdss.id
}
# Read by the single VM root; a public VM gets its public IP on the NIC in this subnet
output "PUB_SUBNET_ID" {
  value = azurerm_subnet.subnet_priv.id
}
output "VNET_ID" {
  value = azurerm_virtual_network.vnet.id
}
output "DB_SUBNET_ID" {
  value = var.DEPLOY_MDSS && var.DEPLOY_MDSS_POSTGRES ? azurerm_subnet.subnet_db[0].id : ""
}
output "PE_SUBNET_ID" {
  value = var.DEPLOY_MDSS && var.DEPLOY_MDSS_REDIS ? azurerm_subnet.subnet_pe[0].id : ""
}


