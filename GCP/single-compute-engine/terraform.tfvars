# General variables

PROJECT_ID           = "<PROJECT_ID>"
GCP_CREDENTIALS_FILE = "" # path to a service account key, empty uses ADC
MD_ENV_NAME          = "metadefender"
MD_REGION            = "us-central1"
MD_ZONE              = "us-central1-a"
MD_VPC_CIDR          = "192.168.0.0/16"
PUBLIC_ENVIRONMENT   = true

# MetaDefender Storage Security variables

DEPLOY_MDSS               = true
MDSS_IMAGE                = "" # empty: the latest published MDSS image, kept after the first apply
MDSS_INSTANCE_TYPE        = "e2-standard-8"
DEPLOY_MDSS_POSTGRES      = false # Cloud SQL for PostgreSQL on a private IP
MDSS_POSTGRES_TIER        = "db-custom-16-32768"
DEPLOY_MDSS_REDIS         = false # Memorystore for Redis on a private IP
MDSS_REDIS_MEMORY_SIZE_GB = 6
MDSS_REDIS_TIER           = "STANDARD_HA" # BASIC: one node, for tests only
DEPLOY_MDSS_RABBITMQ      = false         # RabbitMQ on CloudAMQP
MDSS_CLOUDAMQP_PLAN       = "bunny-1"
MDSS_CLOUDAMQP_REGION     = "" # empty: google-compute-engine::<MD_REGION>
# CLOUDAMQP_API_KEY         = "<key>" # or TF_VAR_CLOUDAMQP_API_KEY, which any value here overrides
