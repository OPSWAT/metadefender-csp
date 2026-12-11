# General variables

RG_NAME                 = "opswatmd" # Prefix to add to all the resources
MD_REGION               = "eastus" # Region for all the resources
MD_VNET_CIDR            = "192.168.0.0/16"  # VPC CIDR where to create the MetaDefender products
PUBLIC_ENVIRONMENT      = true
APIKEY_GENERATION       = false
IMPORT_RG               = false
VM_PWD                  = ""
LICENSE_AUTOMATION_FUNCTION   = true

# MetaDefender Core variables

DEPLOY_CORE             = true
CORE_INSTANCE_TYPE      = "Standard_D8s_v5"   # Instance type for MetaDefender Core
LICENSE_KEY_CORE        = ""
APIKEY                  = ""
CORE_USER               = "admin"
CORE_PWD                = ""
OFFER_PRODUCT_CORE      = "opswat-mdcore-linux"  # Windows opswat-mdcore-windows
SKU_CORE                = "opswat-mdcore-linux"  # Windows opswat-mdcore-windows
NUMBER_INSTANCES_CORE   = 2

# MetaDefender ICAP variables

DEPLOY_ICAP             = false					# true to deploy ICAP together with Core
ICAP_INSTANCE_TYPE      = "Standard_D8s_v5"   # Instance type for MetaDefender Storage Security
LICENSE_KEY_ICAP        = ""
OFFER_PRODUCT_ICAP      = "opswat-metadefender-icap-server-linux"  # Windows opswat-icap-windows
SKU_ICAP                = "opswat-metadefender-icap-server-linux"  # Windows opswat-metadefender-icap-windows
NUMBER_INSTANCES_ICAP   = 2

# MetaDefender Storage Security variables

DEPLOY_MDSS             = false                  # true to deploy MetaDefender Storage Security
MDSS_INSTANCE_TYPE      = "Standard_D8s_v5"
OFFER_PRODUCT_MDSS      = "opswat-mdss-ubuntu"
SKU_MDSS                = "opswatmdssubuntu"
NUMBER_INSTANCES_MDSS   = 1   # first machine runs the first-time setup; raise it afterwards (az vmss scale)
MDSS_SPOT_ENABLED       = false   # true: instances above MDSS_ON_DEMAND_BASE run on Spot capacity
MDSS_ON_DEMAND_BASE     = 1
# Every instance in the scale set must use the same PostgreSQL, Redis and RabbitMQ
DEPLOY_MDSS_POSTGRES    = true   # Azure Database for PostgreSQL flexible server
MDSS_POSTGRES_SKU_NAME  = "GP_Standard_D16ds_v5"
DEPLOY_MDSS_REDIS       = true   # Azure Managed Redis behind a private endpoint
MDSS_REDIS_SKU_NAME     = "Balanced_B5"
MDSS_REDIS_HIGH_AVAILABILITY = true   # false: one node, for tests only
DEPLOY_MDSS_RABBITMQ    = true   # RabbitMQ on CloudAMQP
MDSS_CLOUDAMQP_PLAN     = "bunny-1"
MDSS_CLOUDAMQP_REGION   = ""      # empty: azure-arm::<MD_REGION>
# CLOUDAMQP_API_KEY       = "<key>" # or TF_VAR_CLOUDAMQP_API_KEY, which any value here overrides
# MDSS first-time setup; leave the key empty to set MDSS up in the web interface
MDSS_ACTIVATION_KEY     = ""
MDSS_ADMIN_USER         = "admin"
MDSS_ADMIN_EMAIL        = ""
MDSS_LB_HEALTH_PATH     = "/api/health"   # /api/readyz from MDSS 4.7.0 images on
