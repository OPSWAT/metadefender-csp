variable "ENV_NAME" {
  type    = string
  default = "metadefender-test"
}
variable "APP_NAME" {
  type    = string
  default = "MDSS"
}
variable "MD_REGION" {
  type    = string
  default = ""
}
variable "PRODUCT_ID" {
  type    = string
  default = "3mup1qubt6hwmup405eljau0k"
}
# Empty: the newest AWS Marketplace image of PRODUCT_ID
variable "AMI_ID" {
  type    = string
  default = ""
}
variable "SG_ID" {
  type    = string
  default = ""
}
variable "VPC_ID" {
  type    = string
  default = ""
}
variable "INSTANCE_TYPE" {
  type    = string
  default = "t3.xlarge"
}
variable "PUB_SUBNET_IDS" {
  type    = list(string)
  default = []
}
variable "PRIV_SUBNET_IDS" {
  type    = list(string)
  default = []
}
variable "WARM_POOL_ENABLED" {
  type    = bool
  default = false
}
variable "AUTOSCALING" {
  type    = bool
  default = false
}
variable "APP_PORT" {
  type    = number
  default = 8008
}
variable "PUBLIC" {
  type    = bool
  default = true
}
variable "DEPLOY_MDSS_AMAZONMQ" {
  type    = bool
  default = false
}
variable "MDSS_AMAZONMQ_SECRET_ARN" {
  type    = string
  default = ""
}
variable "DEPLOY_MDSS_POSTGRES" {
  type    = bool
  default = false
}
variable "MDSS_POSTGRES_SECRET_ARN" {
  type    = string
  default = ""
}
variable "DEPLOY_MDSS_ELASTICACHE" {
  type    = bool
  default = false
}
variable "MDSS_ELASTICACHE_SECRET_ARN" {
  type    = string
  default = ""
}
variable "MDSS_IAM_INSTANCE_PROFILE_ARN" {
  type    = string
  default = ""
}
variable "DEPLOY_MDSS_ONBOARDING" {
  type    = bool
  default = false
}
variable "MDSS_ONBOARDING_SECRET_ARN" {
  type    = string
  default = ""
}
variable "ASG_MIN_SIZE" {
  type    = number
  default = 0
}
variable "ASG_MAX_SIZE" {
  type    = number
  default = 2
}
variable "ASG_DESIRED_CAPACITY" {
  type    = number
  default = 1
}
# /api/readyz exists from MDSS 4.7.0; use /api/health for older images
variable "MDSS_LB_HEALTH_PATH" {
  type    = string
  default = "/api/readyz"
}

# Replace an instance whose own /api/health stopped answering
variable "MDSS_REPLACE_UNHEALTHY" {
  type    = bool
  default = true
}
# Seconds a new instance has to start MDSS before it can be replaced
variable "MDSS_HEALTH_GRACE_PERIOD" {
  type    = number
  default = 600
}

# Spot capacity for the instances above MDSS_ON_DEMAND_BASE
variable "MDSS_SPOT_ENABLED" {
  type    = bool
  default = false
}
variable "MDSS_ON_DEMAND_BASE" {
  type    = number
  default = 1
}
# More instance types make Spot capacity easier to find; empty uses the group's instance type only
variable "MDSS_SPOT_INSTANCE_TYPES" {
  type    = list(string)
  default = []
}
