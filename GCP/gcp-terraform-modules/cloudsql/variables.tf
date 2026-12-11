variable "ENV_NAME" {
  type = string
}
variable "MD_REGION" {
  type = string
}
variable "VPC_ID" {
  type = string
}
variable "MDSS_POSTGRES_VERSION" {
  type    = string
  default = "POSTGRES_17"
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
variable "MDSS_POSTGRES_AVAILABILITY_TYPE" {
  type    = string
  default = "ZONAL"
}
variable "MDSS_POSTGRES_DELETION_PROTECTION" {
  type    = bool
  default = false
}
