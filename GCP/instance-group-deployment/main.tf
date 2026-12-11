locals {
  # The managed services belong to MDSS: none of them is created without it
  mdss_postgres = var.DEPLOY_MDSS && var.DEPLOY_MDSS_POSTGRES
  mdss_redis    = var.DEPLOY_MDSS && var.DEPLOY_MDSS_REDIS
  mdss_rabbitmq = var.DEPLOY_MDSS && var.DEPLOY_MDSS_RABBITMQ
}

module "metadefender_network" {
  source = "../gcp-terraform-modules/networking"

  ENV_NAME             = var.MD_ENV_NAME
  MD_REGION            = var.MD_REGION
  VPC_CIDR             = var.MD_VPC_CIDR
  DEPLOY_MDSS          = var.DEPLOY_MDSS
  DEPLOY_MDSS_POSTGRES = local.mdss_postgres
  DEPLOY_MDSS_REDIS    = local.mdss_redis
}

# Metadefender Storage Security resources

locals {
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
  count                      = local.mdss_postgres ? 1 : 0
  source                     = "../gcp-terraform-modules/cloudsql"
  ENV_NAME                   = var.MD_ENV_NAME
  MD_REGION                  = var.MD_REGION
  VPC_ID                     = module.metadefender_network.VPC_ID
  MDSS_POSTGRES_TIER         = var.MDSS_POSTGRES_TIER
  MDSS_POSTGRES_DISK_SIZE_GB = var.MDSS_POSTGRES_DISK_SIZE_GB

  depends_on = [module.metadefender_network]
}

module "metadefender_redis_mdss" {
  count                     = local.mdss_redis ? 1 : 0
  source                    = "../gcp-terraform-modules/memorystore"
  ENV_NAME                  = var.MD_ENV_NAME
  MD_REGION                 = var.MD_REGION
  VPC_ID                    = module.metadefender_network.VPC_ID
  MDSS_REDIS_MEMORY_SIZE_GB = var.MDSS_REDIS_MEMORY_SIZE_GB
  MDSS_REDIS_TIER           = var.MDSS_REDIS_TIER

  depends_on = [module.metadefender_network]
}

module "metadefender_rabbitmq_mdss" {
  count                 = local.mdss_rabbitmq ? 1 : 0
  source                = "../gcp-terraform-modules/cloudamqp"
  ENV_NAME              = var.MD_ENV_NAME
  MDSS_CLOUDAMQP_PLAN   = var.MDSS_CLOUDAMQP_PLAN
  MDSS_CLOUDAMQP_REGION = var.MDSS_CLOUDAMQP_REGION != "" ? var.MDSS_CLOUDAMQP_REGION : "google-compute-engine::${var.MD_REGION}"
}

module "metadefender_computing_mdss" {
  count            = var.DEPLOY_MDSS ? 1 : 0
  source           = "../gcp-terraform-modules/computing"
  ENV_NAME         = var.MD_ENV_NAME
  APP_NAME         = "mdss"
  MD_REGION        = var.MD_REGION
  MD_ZONE          = var.MD_ZONE
  PUBLIC           = var.PUBLIC_ENVIRONMENT
  APP_PORT         = var.MDSS_PORT
  INSTANCE_TYPE    = var.MDSS_INSTANCE_TYPE
  IMAGE            = var.MDSS_IMAGE
  SUBNET_ID        = module.metadefender_network.SUBNET_ID
  DEPLOY_MDSS      = var.DEPLOY_MDSS
  MDSS_SETTINGS    = local.mdss_settings
  AUTOSCALING      = true
  NUMBER_INSTANCES = var.NUMBER_INSTANCES_MDSS
  SPOT_INSTANCES   = var.SPOT_INSTANCES_MDSS
  MDSS_ONBOARDING    = local.mdss_onboarding
  LB_HEALTH_PATH     = var.MDSS_LB_HEALTH_PATH

  depends_on = [module.metadefender_network, module.metadefender_postgres_mdss, module.metadefender_redis_mdss, module.metadefender_rabbitmq_mdss]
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
