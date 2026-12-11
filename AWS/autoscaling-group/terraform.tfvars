# General variables

MD_ENV_NAME                 = "metadefender"
MD_REGION                   = "eu-central-1"
#ACCESS_KEY_ID              = "<ACCESS_KEY_ID>"
#SECRET_ACCESS_KEY          = "<SECRET_ACCESS_KEY>"
MD_VPC_CIDR                 = "192.168.0.0/16"
PUBLIC_ENVIRONMENT          = true
WARM_POOL_ENABLED           = false
APIKEY_GENERATION           = true
LICENSE_AUTOMATION_LAMBDA   = false

# MetaDefender Core variables

DEPLOY_CORE             = true
CORE_PRODUCT_ID 	    = "ani6v4vb5z4t87cymrfg3m451" # For Windows it is "9s8powksm1cj7fuafdnv0sfj9"
CORE_INSTANCE_TYPE      = "c5.2xlarge"
LICENSE_KEY_CORE        = ""
CORE_PWD                = ""
CORE_PORT               = 8008


# MetaDefender ICAP variables

DEPLOY_ICAP             = false
ICAP_PRODUCT_ID         = "b1w10ei2pw2vgpdsjw44pbffr" # For Windows it is 
ICAP_PORT               = 8048
ICAP_INSTANCE_TYPE      = "c5.2xlarge"
ICAP_PWD                = ""
LICENSE_KEY_ICAP        = ""

# MetaDefender Storage Security variables

DEPLOY_MDSS             = false   # true to deploy MetaDefender Storage Security
MDSS_PRODUCT_ID         = "3mup1qubt6hwmup405eljau0k" # MetaDefender Storage Security LINUX ID in AWS Marketplace
MDSS_INSTANCE_TYPE      = "c5.2xlarge"

# Every instance in the group must use the same PostgreSQL, Redis and RabbitMQ
DEPLOY_MDSS_POSTGRES    = true
MDSS_POSTGRES_INSTANCE_CLASS = "db.m7g.4xlarge" # 16 vCPU, the General System Requirements minimum
DEPLOY_MDSS_ELASTICACHE = true
MDSS_ELASTICACHE_NODE_TYPE = "cache.m5.large"
DEPLOY_MDSS_AMAZONMQ    = true
MDSS_AMAZONMQ_INSTANCE_TYPE = "mq.m7g.large"

# MDSS group size and scaling (one machine first: it runs the first-time setup)
MDSS_INSTANCES          = 1

# MDSS first-time setup; leave the key empty to set MDSS up in the web interface
MDSS_ACTIVATION_KEY     = ""
MDSS_ADMIN_USER         = "admin"
MDSS_ADMIN_EMAIL        = ""
MDSS_LB_HEALTH_PATH     = "/api/health"   # /api/readyz from MDSS 4.7.0 images on
MDSS_REPLACE_UNHEALTHY  = true            # replace an instance whose /api/health stopped answering
MDSS_HEALTH_GRACE_PERIOD = 600            # seconds a new instance has to start MDSS

# MDSS on Spot: instances above MDSS_ON_DEMAND_BASE run on Spot capacity
MDSS_SPOT_ENABLED       = false
MDSS_ON_DEMAND_BASE     = 1
MDSS_SPOT_INSTANCE_TYPES = []             # e.g. ["c5.2xlarge", "c5a.2xlarge", "c6i.2xlarge"]
