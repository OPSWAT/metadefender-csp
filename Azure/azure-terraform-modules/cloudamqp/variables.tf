variable "ENV_NAME" {
  type = string
}
# Dedicated plan: shared plans cannot change the consumer timeout MDSS needs for long scans
variable "MDSS_CLOUDAMQP_PLAN" {
  type    = string
  default = "bunny-1"
}
variable "MDSS_CLOUDAMQP_REGION" {
  description = "CloudAMQP region, for example azure-arm::eastus or google-compute-engine::us-central1"
  type        = string
}
