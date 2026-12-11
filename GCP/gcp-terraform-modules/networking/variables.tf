variable "ENV_NAME" {
  type    = string
  default = "metadefender"
}
variable "MD_REGION" {
  type = string
}
variable "VPC_CIDR" {
  type    = string
  default = "192.168.0.0/16"
}
variable "DEPLOY_MDSS" {
  type    = bool
  default = false
}
variable "DEPLOY_MDSS_POSTGRES" {
  type    = bool
  default = false
}
variable "DEPLOY_MDSS_REDIS" {
  type    = bool
  default = false
}
