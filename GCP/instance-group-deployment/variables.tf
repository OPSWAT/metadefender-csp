variable "PROJECT_ID" {
  type = string
}
variable "GCP_CREDENTIALS_FILE" {
  type    = string
  default = ""
}
variable "MD_ENV_NAME" {
  type    = string
  default = "metadefender"
}
variable "MD_REGION" {
  type    = string
  default = "us-central1"
}
variable "MD_ZONE" {
  type    = string
  default = "us-central1-a"
}
variable "MD_VPC_CIDR" {
  type    = string
  default = "192.168.0.0/16"
}
variable "PUBLIC_ENVIRONMENT" {
  type    = bool
  default = true
}

variable "DEPLOY_MDSS" {
  type    = bool
  default = true
}
variable "MDSS_IMAGE" {
  description = "MetaDefender Storage Security image from the Google Cloud Marketplace. Empty uses the latest published image"
  type        = string
  default     = ""
}
variable "MDSS_INSTANCE_TYPE" {
  type    = string
  default = "e2-standard-8"
}
variable "MDSS_PORT" {
  type    = number
  default = 80
}
# Fixed size: start with one machine, which runs the first-time setup, then raise it
variable "NUMBER_INSTANCES_MDSS" {
  type    = number
  default = 1
}
# /api/readyz exists from MDSS 4.7.0; use /api/health for older images
variable "MDSS_LB_HEALTH_PATH" {
  type    = string
  default = "/api/readyz"
}
# First-time setup: register the administrator and activate the license. Empty key = set up MDSS by hand.
variable "MDSS_ACTIVATION_KEY" {
  type      = string
  default   = ""
  sensitive = true
}
variable "MDSS_ADMIN_USER" {
  type    = string
  default = "admin"
}
variable "MDSS_ADMIN_EMAIL" {
  type    = string
  default = ""
}

variable "DEPLOY_MDSS_POSTGRES" {
  type    = bool
  default = false
}
# 16 vCPU and 32 GB, the General System Requirements minimum for an advanced deployment
variable "MDSS_POSTGRES_TIER" {
  type    = string
  default = "db-custom-16-32768"
}
variable "MDSS_POSTGRES_DISK_SIZE_GB" {
  type    = number
  default = 380
}
variable "DEPLOY_MDSS_REDIS" {
  type    = bool
  default = false
}
variable "MDSS_REDIS_MEMORY_SIZE_GB" {
  type    = number
  default = 6
}
# STANDARD_HA has a replica and automatic failover; BASIC is one node, for tests only
variable "MDSS_REDIS_TIER" {
  type    = string
  default = "STANDARD_HA"
}
variable "DEPLOY_MDSS_RABBITMQ" {
  type    = bool
  default = false
}
variable "MDSS_CLOUDAMQP_PLAN" {
  type    = string
  default = "bunny-1"
}
# CloudAMQP region as <cloud>::<region>, e.g. azure-arm::germanywestcentral; empty = MD_REGION
variable "MDSS_CLOUDAMQP_REGION" {
  type    = string
  default = ""
}
variable "CLOUDAMQP_API_KEY" {
  type      = string
  default   = ""
  sensitive = true
}

# MDSS on Spot: machines added to NUMBER_INSTANCES_MDSS, on Spot capacity
variable "SPOT_INSTANCES_MDSS" {
  type    = number
  default = 0
}
