output "MD_ENV_NAME" {
  value = var.MD_ENV_NAME
}
output "MD_REGION" {
  value = var.MD_REGION
}
output "VPC_ID" {
  value = module.metadefender_network.VPC_ID
}
output "MDSS_PUBLIC_IP" {
  value = var.DEPLOY_MDSS ? module.metadefender_computing_mdss[0].PUBLIC_IP : ""
}
output "MDSS_PRIVATE_IP" {
  value = var.DEPLOY_MDSS ? module.metadefender_computing_mdss[0].PRIVATE_IP : ""
}
output "MDSS_IMAGE" {
  value = var.DEPLOY_MDSS ? module.metadefender_computing_mdss[0].IMAGE : ""
}
