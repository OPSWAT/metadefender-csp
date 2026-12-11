variable "RG_NAME" {
  type = string
}
variable "MD_REGION" {
  type = string
}
variable "VNET_ID" {
  type = string
}
variable "SUBNET_ID" {
  description = "Subnet delegated to Microsoft.DBforPostgreSQL/flexibleServers"
  type        = string
}
variable "MDSS_POSTGRES_VERSION" {
  type    = string
  default = "17"
}
# 16 vCPU, the minimum in General System Requirements for an advanced deployment
variable "MDSS_POSTGRES_SKU_NAME" {
  type    = string
  default = "GP_Standard_D16ds_v5"
}
# 512 GiB, the first flexible server size above the 380 GB minimum
variable "MDSS_POSTGRES_STORAGE_MB" {
  type    = number
  default = 524288
}
