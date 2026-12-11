variable "ENV_NAME" {
  type    = string
  default = "metadefender"
}
variable "APP_NAME" {
  type = string
}
variable "MD_REGION" {
  type = string
}
variable "MD_ZONE" {
  type = string
}
variable "AUTOSCALING" {
  type    = bool
  default = false
}
variable "NUMBER_INSTANCES" {
  type    = number
  default = 1
}
variable "PUBLIC" {
  type    = bool
  default = true
}
variable "APP_PORT" {
  type    = number
  default = 80
}
variable "INSTANCE_TYPE" {
  type = string
}
variable "IMAGE" {
  description = "Image of the product, as a self link or projects/<project>/global/images/<image>. Empty uses the latest image of IMAGE_FAMILY"
  type        = string
  default     = ""
}
variable "IMAGE_FAMILY" {
  type    = string
  default = "mdss-marketplace-final"
}
variable "IMAGE_PROJECT" {
  type    = string
  default = "opswat-public"
}
variable "DISK_SIZE_GB" {
  type    = number
  default = 150
}
variable "SUBNET_ID" {
  type = string
}
variable "DEPLOY_MDSS" {
  type    = bool
  default = false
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
# /api/readyz exists from MDSS 4.7.0; use /api/health for older images
variable "LB_HEALTH_PATH" {
  type    = string
  default = "/api/readyz"
}

# Spot machines added to the standard ones, in a group of their own
variable "SPOT_INSTANCES" {
  type    = number
  default = 0
}
