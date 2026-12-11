output "MD_ENV_NAME" {
  value = var.MD_ENV_NAME
}
output "MD_REGION" {
  value = var.MD_REGION
}
output "VPC_ID" {
  value = module.metadefender_network.VPC_ID
}
output "MDSS_LB_IP" {
  value = var.DEPLOY_MDSS ? module.metadefender_computing_mdss[0].LB_IP : ""
}

output "MDSS_ADMIN_USER" {
  value = local.mdss_onboarding_enabled ? var.MDSS_ADMIN_USER : null
}
output "MDSS_ADMIN_PASSWORD" {
  value     = local.mdss_onboarding_enabled ? random_password.mdss_admin[0].result : null
  sensitive = true
}
output "MDSS_IMAGE" {
  value = var.DEPLOY_MDSS ? module.metadefender_computing_mdss[0].IMAGE : ""
}
