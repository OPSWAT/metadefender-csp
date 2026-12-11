  variable "ENV_NAME" {
    type    = string
    default = "metadefender-test"
  }
  variable "PRIV_SUBNET_IDS" {
    type = list(string)
    default = []
  }
  variable "MDSS_POSTGRES_VERSION" {
    type    = string
    default = "17"
  }
  # 16 vCPU, the minimum in General System Requirements for an advanced deployment
  variable "MDSS_POSTGRES_INSTANCE_CLASS" {
    type    = string
    default = "db.m7g.4xlarge"
  }
  variable "MDSS_POSTGRES_STORAGE_GB" {
    type    = number
    default = 380
  }
  variable "MDSS_POSTGRES_MAX_STORAGE_GB" {
    type    = number
    default = 1000
  }
  variable "MDSS_POSTGRES_MULTI_AZ" {
    type    = bool
    default = false
  }
  variable "SG_ID" {
    type    = string
    default = ""
  }
