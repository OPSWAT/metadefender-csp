resource "random_password" "postgres_password" {
  length  = 32
  special = false
}

resource "random_string" "suffix" {
  length  = 6
  special = false
  upper   = false
}

locals {
  username = "mdssadmin"
}

# Cloud SQL blocks a deleted instance name for about a week, hence the random suffix
resource "google_sql_database_instance" "service" {
  name                = "${var.ENV_NAME}-mdss-pg-${random_string.suffix.result}"
  region              = var.MD_REGION
  database_version    = var.MDSS_POSTGRES_VERSION
  deletion_protection = var.MDSS_POSTGRES_DELETION_PROTECTION

  settings {
    # PostgreSQL 16+ defaults to Enterprise Plus, which does not take db-custom tiers
    edition           = "ENTERPRISE"
    tier              = var.MDSS_POSTGRES_TIER
    disk_size         = var.MDSS_POSTGRES_DISK_SIZE_GB
    disk_autoresize   = true
    availability_type = var.MDSS_POSTGRES_AVAILABILITY_TYPE

    ip_configuration {
      ipv4_enabled    = false
      private_network = var.VPC_ID
    }

    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = true
    }
  }

}

resource "google_sql_database" "mdss" {
  name     = "MDSS"
  instance = google_sql_database_instance.service.name
}

resource "google_sql_user" "mdss" {
  name     = local.username
  instance = google_sql_database_instance.service.name
  password = random_password.postgres_password.result
  # PostgreSQL refuses to drop a user that still owns MDSS tables; deleting the instance removes it
  deletion_policy = "ABANDON"
}
