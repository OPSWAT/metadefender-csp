variable "ENV_NAME" {
  type = string
}
variable "MDSS_ADMIN_USER" {
  type = string
}
variable "MDSS_ADMIN_EMAIL" {
  type = string
}
variable "MDSS_ACTIVATION_KEY" {
  type      = string
  sensitive = true
}
