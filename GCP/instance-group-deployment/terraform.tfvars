# General variables

PROJECT_ID           = "<PROJECT_ID>"
GCP_CREDENTIALS_FILE = "" # path to a service account key, empty uses ADC
MD_ENV_NAME          = "metadefender"
MD_REGION            = "us-central1"
MD_ZONE              = "us-central1-a"
MD_VPC_CIDR          = "192.168.0.0/16"
PUBLIC_ENVIRONMENT   = true

# MetaDefender Storage Security variables

DEPLOY_MDSS           = true
MDSS_IMAGE            = "" # empty: the latest published MDSS image, kept after the first apply
MDSS_INSTANCE_TYPE    = "e2-standard-8"
NUMBER_INSTANCES_MDSS   = 1 # first machine runs the first-time setup; raise it afterwards
SPOT_INSTANCES_MDSS     = 0 # machines on Spot capacity, added to the ones above
MDSS_LB_HEALTH_PATH     = "/api/health" # images older than MDSS 4.7.0 have no /api/readyz; use /api/readyz from 4.7.0 on
# Every instance in the group must use the same PostgreSQL, Redis and RabbitMQ
DEPLOY_MDSS_POSTGRES      = true # Cloud SQL for PostgreSQL on a private IP
MDSS_POSTGRES_TIER        = "db-custom-16-32768"
DEPLOY_MDSS_REDIS         = true # Memorystore for Redis on a private IP
MDSS_REDIS_MEMORY_SIZE_GB = 6
MDSS_REDIS_TIER           = "STANDARD_HA" # BASIC: one node, for tests only
DEPLOY_MDSS_RABBITMQ      = true # RabbitMQ on CloudAMQP
MDSS_CLOUDAMQP_PLAN       = "bunny-1"
MDSS_CLOUDAMQP_REGION     = "" # empty: google-compute-engine::<MD_REGION>
# CLOUDAMQP_API_KEY         = "<key>" # or TF_VAR_CLOUDAMQP_API_KEY, which any value here overrides

# MDSS first-time setup; leave the key empty to set MDSS up in the web interface
MDSS_ACTIVATION_KEY = ""
MDSS_ADMIN_USER     = "admin"
MDSS_ADMIN_EMAIL    = ""
