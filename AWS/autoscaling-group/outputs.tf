output "MD_ENV_NAME" {
  value = var.MD_ENV_NAME
}

output "VPC_ID" {
  value = module.metadefender_network.VPC_ID
}

output "MD_REGION" {
  value = var.MD_REGION
}
output "APIKEY" {
  value = var.LICENSE_KEY_CORE != "" && var.APIKEY_GENERATION ? random_bytes.apikey[0].hex : "LICENSE_KEY and APIKEY_GENERATION needed for this value"
  sensitive = true
}

output "MDSS_ADMIN_USER" {
  value = local.mdss_onboarding ? var.MDSS_ADMIN_USER : null
}
output "MDSS_ADMIN_PASSWORD" {
  value     = local.mdss_onboarding ? module.metadefender_onboarding_mdss[0].admin_password : null
  sensitive = true
}
