variable "ENV_NAME" {
  description = "The environment name (e.g., dev, staging, prod)."
  type        = string
}

variable "APP_NAME" {
  description = "The name of the application."
  type        = string
}

variable "DEPLOY_MDSS_POSTGRES" {
  type    = bool
  default = false
}
variable "DEPLOY_MDSS_AMAZONMQ" {
  type    = bool
  default = false
}
variable "DEPLOY_MDSS_ELASTICACHE" {
  type    = bool
  default = false
}

variable "MDSS_POSTGRES_ARN" {
    type = string
    default = ""
}
variable "MDSS_AMAZONMQ_ARN" {
    type = string
    default = ""
}
variable "MDSS_ELASTICACHE_ARN" {
    type = string
    default = ""
}
variable "DEPLOY_MDSS_ONBOARDING" {
  type    = bool
  default = false
}
variable "MDSS_ONBOARDING_ARN" {
  type    = string
  default = null
}

# AutoScaling group whose instances may report themselves unhealthy; empty for none
variable "HEALTH_REPORT_ASG_NAME" {
  type    = string
  default = ""
}
