  variable "RG_NAME" {
    type    = string
    default = "metadefender-test"
  }
  variable "IMPORT_RG" {
    type    = bool
    default = false
  }
  variable "VM_PWD" {
    type        = string
    sensitive   = true
  }
  variable "MD_REGION" {
    type    = string
    default = "eastus"
  }

  variable "VM_KEY_NAME" {
    type    = string
    default = ""
  }
  variable "MD_VNET_CIDR" {
    type = string
    default = "192.168.0.0/16"
  }
  variable "PUBLIC_ENVIRONMENT" {
    type = bool
    default = true
  }

  variable "APIKEY_GENERATION" {
    type = bool
    default = false
  }

  variable "LICENSE_AUTOMATION_FUNCTION" {
    type = bool
    default = false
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

  variable "APIKEY" {
    type = string
    default = ""
  }
  variable "CORE_USER" {
    type = string
    default = ""
  }
  variable "CORE_PWD" {
    type = string
    default = ""
  }

  variable "CORE_PORT" {
    type = number
    default = 8008
  }
  variable "NUMBER_INSTANCES_CORE" {
    type = number
    default = 2
  }
  variable "NUMBER_INSTANCES_ICAP" {
    type = number
    default = 2
  }
  variable "SKU_CORE" {
    type    = string
    default = ""
  }
  variable "OFFER_PRODUCT_CORE" {
    type    = string
    default = ""
  }

  variable "DEPLOY_ICAP" {
    type = bool
    default = false
  }

  variable "ICAP_PRODUCT_ID" {
    type    = string
    default = "b1w10ei2pw2vgpdsjw44pbffr"
  }

  variable "ICAP_INSTANCE_TYPE" {
    type    = string
    default = "c5.2xlarge"
  }

  variable "LICENSE_KEY_ICAP" {
    type = string
    default = ""
  }

  variable "ICAP_PORT" {
    type = number
    default = 8048
  }
  variable "SKU_ICAP" {
    type    = string
    default = ""
  }
  variable "OFFER_PRODUCT_ICAP" {
    type    = string
    default = ""
  }

  variable "DEPLOY_MDSS" {
    type = bool
    default = true
  }
  variable "DEPLOY_MDSS_POSTGRES" {
    type = bool
    default = false
  }
  variable "DEPLOY_MDSS_REDIS" {
    type = bool
    default = false
  }
  variable "DEPLOY_MDSS_RABBITMQ" {
    type = bool
    default = false
  }
  # 16 vCPU and 512 GiB, the General System Requirements minimum for an advanced deployment
  variable "MDSS_POSTGRES_SKU_NAME" {
    type    = string
    default = "GP_Standard_D16ds_v5"
  }
  variable "MDSS_POSTGRES_STORAGE_MB" {
    type    = number
    default = 524288
  }
  variable "MDSS_REDIS_SKU_NAME" {
    type    = string
    default = "Balanced_B5"
  }
  # A replica on a second node; false = one node, for tests only
  variable "MDSS_REDIS_HIGH_AVAILABILITY" {
    type    = bool
    default = true
  }
  variable "MDSS_CLOUDAMQP_PLAN" {
    type    = string
    default = "bunny-1"
  }
  # CloudAMQP region as <cloud>::<region>, e.g. azure-arm::westeurope; empty = MD_REGION
  variable "MDSS_CLOUDAMQP_REGION" {
    type    = string
    default = ""
  }
  variable "CLOUDAMQP_API_KEY" {
    type      = string
    default   = ""
    sensitive = true
  }
  # Fixed size: start with one machine, which runs the first-time setup, then raise it
  variable "NUMBER_INSTANCES_MDSS" {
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

  variable "MDSS_PRODUCT_ID" {
    type    = string
    default = "3mup1qubt6hwmup405eljau0k"
  }

  variable "MDSS_INSTANCE_TYPE" {
    type    = string
    default = "c5.2xlarge"
  }

  variable "MDSS_PORT" {
    type = number
    default = 80
  }
  variable "SKU_MDSS" {
    type    = string
    default = ""
  }
  variable "OFFER_PRODUCT_MDSS" {
    type    = string
    default = ""
  }
  # Your own MDSS image (a Compute Gallery image version ID) instead of the Azure Marketplace one; empty uses OFFER_PRODUCT_MDSS and SKU_MDSS
  variable "MDSS_IMAGE_ID" {
    type    = string
    default = ""
  }
  # /api/readyz exists from MDSS 4.7.0; use /api/health for older images
  variable "MDSS_LB_HEALTH_PATH" {
    type    = string
    default = "/api/readyz"
  }

  # MDSS on Spot: instances above MDSS_ON_DEMAND_BASE run on Spot capacity
  variable "MDSS_SPOT_ENABLED" {
    type    = bool
    default = false
  }
  variable "MDSS_ON_DEMAND_BASE" {
    type    = number
    default = 1
  }
