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
  description = "Subnet for the private endpoint"
  type        = string
}
# About 6 GB, the memory the bundled Redis reserves
variable "MDSS_REDIS_SKU_NAME" {
  type    = string
  default = "Balanced_B5"
}
variable "MDSS_REDIS_HIGH_AVAILABILITY" {
  type    = bool
  default = true
}
