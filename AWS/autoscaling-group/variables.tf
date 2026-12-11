  variable "MD_ENV_NAME" {
    type    = string
    default = "metadefender-test"
  }

  variable "MD_REGION" {
    type    = string
    default = "eu-central-1"
  }

  variable "ACCESS_KEY_ID" {
    type    = string
    default = ""
  }

  variable "SECRET_ACCESS_KEY" {
    type    = string
    default = ""
  }
  variable "MD_VPC_CIDR" {
    type = string
    default = "192.168.0.0/16"
  }

    variable "DEPLOY_CORE" {
    type = bool
    default = true
  }

  variable "CORE_PRODUCT_ID" {
    type    = string
    default = "ani6v4vb5z4t87cymrfg3m451"
  }

  variable "CORE_INSTANCE_TYPE" {
    type    = string
    default = "c5.2xlarge"
  }

  variable "LICENSE_KEY_CORE" {
    type = string
    default = ""
  }

  variable "CORE_PWD" {
    type = string
    default = ""
  }
  variable "ICAP_PWD" {
    type = string
    default = ""
  }
  variable "CORE_PORT" {
    type = number
    default = 8008
  }
  variable "WARM_POOL_ENABLED" {
    type = bool
    default = false
  }
  variable "DEPLOY_ICAP" {
    type = bool
    default = false
  }
  variable "LICENSE_AUTOMATION_LAMBDA" {
    type = bool
    default = false
  }
  variable "APIKEY_GENERATION" {
    type = bool
    default = false
  }

  variable "ICAP_PRODUCT_ID" {
    type    = string
    default = "b1w10ei2pw2vgpdsjw44pbffr"
  }
  variable "ICAP_PORT" {
    type = number
    default = 8048
  }

  variable "ICAP_INSTANCE_TYPE" {
    type    = string
    default = "c5.2xlarge"
  }

    variable "DEPLOY_MDSS" {
    type = bool
    default = false
  }

  variable "DEPLOY_MDSS_POSTGRES" {
    type = bool
    default = false
  }

  variable "MDSS_POSTGRES_INSTANCE_CLASS" {
    type = string
    default = "db.m7g.4xlarge"
  }

  variable "DEPLOY_MDSS_AMAZONMQ" {
    type = bool
    default = false
  }

  variable "MDSS_AMAZONMQ_INSTANCE_TYPE" {
    type = string
    default = "mq.m7g.large"
  }
  
  variable "DEPLOY_MDSS_ELASTICACHE" {
    type = bool
    default = false
  }

  variable "MDSS_ELASTICACHE_NODE_TYPE" {
    type = string
    default = "cache.m5.large"
  }

  variable "MDSS_PRODUCT_ID" {
    type    = string
    default = "3mup1qubt6hwmup405eljau0k"
  }
  # Your own MDSS image instead of the AWS Marketplace one; empty uses MDSS_PRODUCT_ID
  variable "MDSS_AMI_ID" {
    type    = string
    default = ""
  }
  variable "MDSS_PORT" {
    type = number
    default = 80
  }

  variable "MDSS_INSTANCE_TYPE" {
    type    = string
    default = "c5.2xlarge"
  }

  variable "LICENSE_KEY_ICAP" {
    type = string
    default = ""
  }
  variable "PUBLIC_ENVIRONMENT" {
    type = bool
    default = true
  }
  # Fixed size: start with one machine, which runs the first-time setup, then raise it
  variable "MDSS_INSTANCES" {
    type    = number
    default = 1
  }
  # First-time setup: register the administrator and activate the license. Empty key = set up MDSS by hand.
  variable "MDSS_ACTIVATION_KEY" {
    type      = string
    default   = ""
    sensitive = true
  }
  variable "MDSS_ADMIN_USER" {
    type    = string
    default = "admin"
  }
  variable "MDSS_ADMIN_EMAIL" {
    type    = string
    default = ""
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
