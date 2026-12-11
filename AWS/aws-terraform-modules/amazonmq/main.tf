# Generate a random password for Amazon MQ
resource "random_password" "mq_password" {
  length  = 16
  special = false
}

# Create secret in AWS Secret Manager
resource "random_pet" "name_suffix" {
  length = 2
}

# Amazon MQ's RabbitMQ 4 defaults stop MDSS: 10 consumers per channel, 512 KiB messages,
# and a consumer timeout shorter than a long scan
resource "aws_mq_configuration" "rabbitmq" {
  name           = "mdss-amazonmq-${var.ENV_NAME}"
  engine_type    = "RabbitMQ"
  engine_version = "4.3"
  data           = <<-EOT
    consumer_timeout = 0
    consumer_max_per_channel = 1000
    max_message_size = 16777216
  EOT
}

# Create an Amazon MQ cluster with RabbitMQ
resource "aws_mq_broker" "rabbitmq_cluster" {
  broker_name        = "mdss-amazonmq-${var.ENV_NAME}"
  engine_type        = "RabbitMQ"
  engine_version     = "4.3"
  host_instance_type = "${var.MDSS_AMAZONMQ_INSTANCE_TYPE}"
  security_groups    = [var.SG_ID]
  subnet_ids         = [var.PRIV_SUBNET_IDS[0]]

  configuration {
    id       = aws_mq_configuration.rabbitmq.id
    revision = aws_mq_configuration.rabbitmq.latest_revision
  }


  user {
    username = "admin"
    password = random_password.mq_password.result
  }

  publicly_accessible  = false
  apply_immediately    = true
  auto_minor_version_upgrade = true

  encryption_options {
    use_aws_owned_key = true
  }

  logs {
    general = true
  }
}

# The host of the broker's own endpoint (scheme://host:port); its domain differs between broker generations
locals {
  mq_host = regex("^[a-z]+://([^:/]+)", aws_mq_broker.rabbitmq_cluster.instances[0].endpoints[0])[0]
}

# Create secret for the MQ URI
resource "aws_secretsmanager_secret" "mq_uri_secret" {
  name        = "${var.ENV_NAME}-amazonmq-uri_${random_pet.name_suffix.id}"
  description = "URI for the Amazon MQ RabbitMQ cluster"
}

# Store the URI in Secrets Manager
resource "aws_secretsmanager_secret_version" "mq_uri_secret_version" {
  secret_id     = aws_secretsmanager_secret.mq_uri_secret.id
  secret_string = jsonencode({
  uri           = "amqps://admin:${random_password.mq_password.result}@${local.mq_host}:5671"
  host          = local.mq_host
  port          = 5671
  username      = "admin"
  password      = random_password.mq_password.result
  })
}