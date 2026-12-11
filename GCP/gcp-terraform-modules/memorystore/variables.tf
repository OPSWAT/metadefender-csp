variable "ENV_NAME" {
  type = string
}
variable "MD_REGION" {
  type = string
}
variable "VPC_ID" {
  type = string
}
# STANDARD_HA has a replica and automatic failover; BASIC is a single node
variable "MDSS_REDIS_TIER" {
  type    = string
  default = "STANDARD_HA"
}
# The memory the bundled Redis reserves
variable "MDSS_REDIS_MEMORY_SIZE_GB" {
  type    = number
  default = 6
}
