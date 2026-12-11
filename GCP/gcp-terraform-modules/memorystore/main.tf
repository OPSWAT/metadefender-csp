resource "google_redis_instance" "service" {
  name               = "${var.ENV_NAME}-mdss-redis"
  region             = var.MD_REGION
  tier               = var.MDSS_REDIS_TIER
  memory_size_gb     = var.MDSS_REDIS_MEMORY_SIZE_GB
  redis_version      = "REDIS_7_2"
  authorized_network = var.VPC_ID
  connect_mode       = "PRIVATE_SERVICE_ACCESS"
  auth_enabled       = true
  # MDSS cannot be given the Memorystore server CA; traffic stays in the VPC and AUTH is on
  transit_encryption_mode = "DISABLED"

  redis_configs = {
    maxmemory-policy = "noeviction"
  }

}
