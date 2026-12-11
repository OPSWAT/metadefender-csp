locals {
  # The managed services belong to MDSS: none of them is created without it
  mdss_postgres = var.DEPLOY_MDSS && var.DEPLOY_MDSS_POSTGRES
  mdss_redis    = var.DEPLOY_MDSS && var.DEPLOY_MDSS_REDIS
  mdss_rabbitmq = var.DEPLOY_MDSS && var.DEPLOY_MDSS_RABBITMQ
}

module "metadefender_resource_manager" {
    source ="../azure-terraform-modules/resource-manager"

    RG_NAME = var.RG_NAME
    IMPORT_RG = var.IMPORT_RG
    MD_REGION = var.MD_REGION

}

module "metadefender_network" {
  source = "../azure-terraform-modules/networking"

  MD_VNET_CIDR              = var.MD_VNET_CIDR
  MD_REGION                 = var.MD_REGION
  RG_NAME                   = var.IMPORT_RG ? var.RG_NAME : module.metadefender_resource_manager.RG_NAME
  DEPLOY_CORE               = var.DEPLOY_CORE
  DEPLOY_ICAP               = var.DEPLOY_ICAP
  DEPLOY_MDSS               = var.DEPLOY_MDSS
  LICENSE_AUTOMATION_FUNCTION      = var.LICENSE_AUTOMATION_FUNCTION
  DEPLOY_MDSS_POSTGRES      = local.mdss_postgres
  DEPLOY_MDSS_REDIS         = local.mdss_redis
}

resource "random_bytes" "apikey" {
  count             = (var.LICENSE_KEY_CORE != "" || var.LICENSE_KEY_ICAP != "") && var.APIKEY_GENERATION  ? 1 : 0
  length            = 18
}


# Metadefender Core resources

module "metadefender_computing_core" {
  source                    = "../azure-terraform-modules/computing"
  count                     = var.DEPLOY_CORE ? 1 : 0
  PUBLIC_ENVIRONMENT        = var.PUBLIC_ENVIRONMENT
  APP_NAME                  = "core"
  MD_REGION                 = var.MD_REGION
  RG_NAME                   = var.IMPORT_RG ? var.RG_NAME : module.metadefender_resource_manager.RG_NAME
  APP_PORT                  = var.CORE_PORT
  LICENSE_KEY               = var.LICENSE_AUTOMATION_FUNCTION ? "" : var.LICENSE_KEY_CORE
  APIKEY                    = var.LICENSE_AUTOMATION_FUNCTION ? "" : var.LICENSE_KEY_CORE != "" && var.APIKEY_GENERATION ? random_bytes.apikey[0].hex : ""
  DEPLOY_CORE               = var.DEPLOY_CORE
  INSTANCE_TYPE             = var.CORE_INSTANCE_TYPE
  VM_PWD                    = var.VM_PWD
  OFFER_PRODUCT             = var.OFFER_PRODUCT_CORE
  SKU                       = var.SKU_CORE
  SUBNET_ID                 = module.metadefender_network.PRIV_SUBNET_ID
  APPGW_SUBNET_ID           = module.metadefender_network.APPGW_SUBNET_ID
  NSG_ID                    = module.metadefender_network.NSG_ID
  AUTOSCALING               = true
  NUMBER_INSTANCES          = var.NUMBER_INSTANCES_CORE

  depends_on = [module.metadefender_network,random_bytes.apikey,module.metadefender_resource_manager]
}

# Metadefender Core License Function handler

module "metadefender_licensing_handler_core" {
  source = "../azure-terraform-modules/licensing-handler-core"
  count             = var.DEPLOY_CORE && var.LICENSE_AUTOMATION_FUNCTION ? 1 :0
  ENV_NAME          = var.RG_NAME
  APP_NAME          = "core"
  RG_NAME           = module.metadefender_resource_manager.RG_NAME
  RG_ID             = module.metadefender_resource_manager.RG_ID
  VMSS_ID           = module.metadefender_computing_core[0].VMSS_ID
  SUBNET_ID         = module.metadefender_network.FUNC_SUBNET_ID
  LOCATION          = var.MD_REGION
  LICENSE_KEY       = var.LICENSE_KEY_CORE
  APIKEY            = var.APIKEY
  CORE_USER         = var.CORE_USER
  CORE_PWD          = var.CORE_PWD

  depends_on = [module.metadefender_network,random_bytes.apikey,module.metadefender_computing_core]
}

# Metadefender ICAP Server resources

module "metadefender_computing_icap" {
  source                    = "../azure-terraform-modules/computing"
  count                     = var.DEPLOY_ICAP ? 1 : 0
  PUBLIC_ENVIRONMENT        = var.PUBLIC_ENVIRONMENT
  APP_NAME                  = "icap"
  MD_REGION                 = var.MD_REGION
  RG_NAME                   = var.IMPORT_RG ? var.RG_NAME : module.metadefender_resource_manager.RG_NAME
  APP_PORT                  = var.ICAP_PORT
  LICENSE_KEY               = var.LICENSE_KEY_ICAP
  APIKEY                    = var.LICENSE_KEY_ICAP != "" && var.APIKEY_GENERATION   ? random_bytes.apikey[0].hex : ""
  LICENSE_AUTOMATION_FUNCTION = var.LICENSE_AUTOMATION_FUNCTION
  DEPLOY_ICAP               = var.DEPLOY_ICAP
  INSTANCE_TYPE             = var.ICAP_INSTANCE_TYPE
  VM_PWD                    = var.VM_PWD
  OFFER_PRODUCT             = var.OFFER_PRODUCT_ICAP
  SKU                       = var.SKU_ICAP
  SUBNET_ID                 = module.metadefender_network.PRIV_SUBNET_ID
  APPGW_SUBNET_ID           = module.metadefender_network.APPGW_SUBNET_ID
  NSG_ID                    = module.metadefender_network.NSG_ID
  AUTOSCALING               = true
  NUMBER_INSTANCES          = var.NUMBER_INSTANCES_ICAP


  depends_on = [module.metadefender_network,random_bytes.apikey,module.metadefender_resource_manager]
}

# Metadefender Storage Security resources

locals {
  mdss_rg = var.IMPORT_RG ? var.RG_NAME : module.metadefender_resource_manager.RG_NAME

  # Same keys as the snippet printed by 'mdss -c start -e'; DISABLED_SERVICES leaves the bundled containers out
  mdss_disabled = compact([local.mdss_postgres ? "postgres" : "", local.mdss_redis ? "redis" : "", local.mdss_rabbitmq ? "rabbitmq" : ""])
  mdss_settings = length(local.mdss_disabled) == 0 ? tomap({}) : merge(
    tomap({ DISABLED_SERVICES = join(",", local.mdss_disabled) }),
    local.mdss_postgres ? tomap({
      POSTGRES_PASSWORD = module.metadefender_postgres_mdss[0].postgres_password
      POSTGRESQL_URL    = module.metadefender_postgres_mdss[0].postgresql_url
    }) : tomap({}),
    local.mdss_redis ? tomap({
      CACHE_SERVICE_URI  = module.metadefender_redis_mdss[0].redis_uri
      CACHE_SERVICE_URL  = module.metadefender_redis_mdss[0].redis_host
      CACHE_SERVICE_PORT = tostring(module.metadefender_redis_mdss[0].redis_port)
    }) : tomap({}),
    local.mdss_rabbitmq ? tomap({
      RABBITMQ_HOST         = module.metadefender_rabbitmq_mdss[0].rabbitmq_host
      RABBITMQ_PORT         = "5671"
      RABBITMQ_DEFAULT_USER = module.metadefender_rabbitmq_mdss[0].rabbitmq_username
      RABBITMQ_DEFAULT_PASS = module.metadefender_rabbitmq_mdss[0].rabbitmq_password
      RABBITMQ_URI          = module.metadefender_rabbitmq_mdss[0].rabbitmq_uri
    }) : tomap({}),
  )
}

module "metadefender_postgres_mdss" {
  count                    = local.mdss_postgres ? 1 : 0
  source                   = "../azure-terraform-modules/postgres-flexible"
  RG_NAME                  = local.mdss_rg
  MD_REGION                = var.MD_REGION
  VNET_ID                  = module.metadefender_network.VNET_ID
  SUBNET_ID                = module.metadefender_network.DB_SUBNET_ID
  MDSS_POSTGRES_SKU_NAME   = var.MDSS_POSTGRES_SKU_NAME
  MDSS_POSTGRES_STORAGE_MB = var.MDSS_POSTGRES_STORAGE_MB

  depends_on = [module.metadefender_network,module.metadefender_resource_manager]
}

module "metadefender_redis_mdss" {
  count                        = local.mdss_redis ? 1 : 0
  source                       = "../azure-terraform-modules/managed-redis"
  RG_NAME                      = local.mdss_rg
  MD_REGION                    = var.MD_REGION
  VNET_ID                      = module.metadefender_network.VNET_ID
  SUBNET_ID                    = module.metadefender_network.PE_SUBNET_ID
  MDSS_REDIS_SKU_NAME          = var.MDSS_REDIS_SKU_NAME
  MDSS_REDIS_HIGH_AVAILABILITY = var.MDSS_REDIS_HIGH_AVAILABILITY

  depends_on = [module.metadefender_network,module.metadefender_resource_manager]
}

module "metadefender_rabbitmq_mdss" {
  count                 = local.mdss_rabbitmq ? 1 : 0
  source                = "../azure-terraform-modules/cloudamqp"
  ENV_NAME              = var.RG_NAME
  MDSS_CLOUDAMQP_PLAN   = var.MDSS_CLOUDAMQP_PLAN
  MDSS_CLOUDAMQP_REGION = var.MDSS_CLOUDAMQP_REGION != "" ? var.MDSS_CLOUDAMQP_REGION : "azure-arm::${var.MD_REGION}"
}

module "metadefender_computing_mdss" {
  source                    = "../azure-terraform-modules/mdss-computing"
  count                     = var.DEPLOY_MDSS ? 1 : 0
  PUBLIC_ENVIRONMENT        = var.PUBLIC_ENVIRONMENT
  APP_NAME                  = "storage-security"
  MD_REGION                 = var.MD_REGION
  RG_NAME                   = local.mdss_rg
  APP_PORT                  = var.MDSS_PORT
  INSTANCE_TYPE             = var.MDSS_INSTANCE_TYPE
  VM_PWD                    = var.VM_PWD
  OFFER_PRODUCT             = var.OFFER_PRODUCT_MDSS
  SKU                       = var.SKU_MDSS
  IMAGE_ID                  = var.MDSS_IMAGE_ID
  SUBNET_ID                 = module.metadefender_network.PRIV_SUBNET_ID
  NSG_ID                    = module.metadefender_network.NSG_ID
  AUTOSCALING               = true
  NUMBER_INSTANCES          = var.NUMBER_INSTANCES_MDSS
  SPOT_ENABLED              = var.MDSS_SPOT_ENABLED
  ON_DEMAND_BASE            = var.MDSS_ON_DEMAND_BASE
  MDSS_SETTINGS             = local.mdss_settings
  MDSS_ONBOARDING           = local.mdss_onboarding
  MDSS_LB_HEALTH_PATH       = var.MDSS_LB_HEALTH_PATH

  depends_on = [module.metadefender_network,module.metadefender_resource_manager,module.metadefender_postgres_mdss,module.metadefender_redis_mdss,module.metadefender_rabbitmq_mdss]
}

# First-time setup: the first machine registers this administrator and activates the license
resource "random_password" "mdss_admin" {
  count            = local.mdss_onboarding_enabled ? 1 : 0
  length           = 24
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2
  override_special = "!#*-_=+."
}

locals {
  mdss_onboarding_enabled = var.DEPLOY_MDSS && nonsensitive(var.MDSS_ACTIVATION_KEY != "")
  mdss_onboarding = local.mdss_onboarding_enabled ? tomap({
    MDSS_ADMIN_USER     = var.MDSS_ADMIN_USER
    MDSS_ADMIN_PASSWORD = random_password.mdss_admin[0].result
    MDSS_ADMIN_EMAIL    = var.MDSS_ADMIN_EMAIL
    MDSS_ACTIVATION_KEY = var.MDSS_ACTIVATION_KEY
  }) : tomap({})
}
