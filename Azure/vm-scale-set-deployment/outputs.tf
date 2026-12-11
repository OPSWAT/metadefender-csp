output "APIKEY" {
  value = var.LICENSE_KEY_CORE != "" && var.APIKEY_GENERATION   ? random_bytes.apikey[0].hex : ""
  sensitive = true
}

output "MDSS_ADMIN_USER" {
  value = local.mdss_onboarding_enabled ? var.MDSS_ADMIN_USER : null
}
output "MDSS_ADMIN_PASSWORD" {
  value     = local.mdss_onboarding_enabled ? random_password.mdss_admin[0].result : null
  sensitive = true
}
