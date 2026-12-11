variable "PUBLIC_ENVIRONMENT" {
  type    = bool
  default = true
}
variable "APP_NAME" {
  type    = string
  default = "storage-security"
}
variable "MD_REGION" {
  type    = string
  default = ""
}
variable "RG_NAME" {
  type    = string
  default = "metadefender"
}
variable "TAGS" {
  description = "Map of the tags to use for the resources that are deployed"
  type        = map(string)
  default = {
    environment = "metadefender"
  }
}
variable "AUTOSCALING" {
  type    = bool
  default = false
}
variable "APP_PORT" {
  type    = number
  default = 8008
}
# customer.env settings for managed services: DISABLED_SERVICES, POSTGRESQL_URL, CACHE_SERVICE_*, RABBITMQ_*
variable "MDSS_SETTINGS" {
  type      = map(string)
  default   = {}
  sensitive = true
}
# First-time setup values for mdss-onboarding.sh: MDSS_ADMIN_USER, MDSS_ADMIN_PASSWORD, MDSS_ADMIN_EMAIL, MDSS_ACTIVATION_KEY
variable "MDSS_ONBOARDING" {
  type      = map(string)
  default   = {}
  sensitive = true
}
variable "INSTANCE_TYPE" {
  type    = string
  default = ""
}
variable "NUMBER_INSTANCES" {
  type    = number
  default = 3
}
variable "VM_PWD" {
  type    = string
  default = ""
}
variable "SKU" {
  type    = string
  default = ""
}
variable "OFFER_PRODUCT" {
  type    = string
  default = ""
}
# Scale set only: a Compute Gallery image version ID used instead of the Marketplace image
variable "IMAGE_ID" {
  type    = string
  default = ""
}
variable "SUBNET_ID" {
  type    = string
  default = ""
}
variable "NSG_ID" {
  type    = string
  default = ""
}
# /api/readyz exists from MDSS 4.7.0; use /api/health for older images
variable "MDSS_LB_HEALTH_PATH" {
  type    = string
  default = "/api/readyz"
}

# Spot capacity for the instances above ON_DEMAND_BASE
variable "SPOT_ENABLED" {
  type    = bool
  default = false
}
variable "ON_DEMAND_BASE" {
  type    = number
  default = 1
}
