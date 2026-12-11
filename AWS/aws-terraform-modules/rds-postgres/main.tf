resource "aws_db_subnet_group" "service" {
  name       = "mdss-postgres-${var.ENV_NAME}"
  subnet_ids = var.PRIV_SUBNET_IDS
}

# Generate random password for PostgreSQL

resource "random_password" "postgres_password" {
  length  = 32
  special = false
}

# Create secret in Secrets Manager
resource "random_pet" "name_suffix" {
  length = 2
}

locals {
  username = "mdss_${replace(var.ENV_NAME, "-", "_")}_admin"
}

resource "aws_db_instance" "service" {
  identifier             = "mdss-postgres-${var.ENV_NAME}"
  engine                 = "postgres"
  engine_version         = var.MDSS_POSTGRES_VERSION
  instance_class         = var.MDSS_POSTGRES_INSTANCE_CLASS
  allocated_storage      = var.MDSS_POSTGRES_STORAGE_GB
  max_allocated_storage  = var.MDSS_POSTGRES_MAX_STORAGE_GB
  storage_type           = "gp3"
  storage_encrypted      = true
  db_name                = "MDSS"
  username               = local.username
  password               = random_password.postgres_password.result
  db_subnet_group_name   = aws_db_subnet_group.service.name
  vpc_security_group_ids = [var.SG_ID]
  multi_az               = var.MDSS_POSTGRES_MULTI_AZ
  publicly_accessible    = false
  skip_final_snapshot    = true
}

# Store the generated password in a secret together with the MDSS connection string
resource "aws_secretsmanager_secret" "postgres_secret" {
  name        = "${var.ENV_NAME}-postgres-password_${random_pet.name_suffix.id}"
  description = "Password and connection string for the PostgreSQL database used in Metadefender Storage Security"
}

resource "aws_secretsmanager_secret_version" "postgres_secret_version" {
  secret_id = aws_secretsmanager_secret.postgres_secret.id
  secret_string = jsonencode({
    host           = aws_db_instance.service.address
    port           = aws_db_instance.service.port
    username       = local.username
    password       = random_password.postgres_password.result
    postgresql_url = "Host=${aws_db_instance.service.address};Port=${aws_db_instance.service.port};Username=${local.username};Password=${random_password.postgres_password.result};Database=MDSS;Timeout=60;CommandTimeout=60;SSL Mode=Require"
  })
}
