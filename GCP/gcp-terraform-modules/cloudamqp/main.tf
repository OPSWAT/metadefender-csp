terraform {
  required_providers {
    cloudamqp = {
      source = "cloudamqp/cloudamqp"
    }
  }
}

# Azure has no managed AMQP 0-9-1 broker (Service Bus speaks AMQP 1.0), so RabbitMQ comes from CloudAMQP
resource "cloudamqp_instance" "service" {
  name   = "${var.ENV_NAME}-mdss-rabbitmq"
  plan   = var.MDSS_CLOUDAMQP_PLAN
  region = var.MDSS_CLOUDAMQP_REGION
  tags   = ["mdss"]
}

# An MDSS service keeps a file's message unacknowledged for as long as the scan takes; CloudAMQP's
# 2-hour consumer timeout would close its channel. -1 turns the timeout off, as on the bundled broker.
resource "cloudamqp_rabbitmq_configuration" "mdss" {
  instance_id      = cloudamqp_instance.service.id
  consumer_timeout = -1
}

locals {
  # url is amqps://<user>:<password>@<host>/<vhost>
  parts = regex("^amqps?://([^:]+):([^@]+)@([^/:]+)", cloudamqp_instance.service.url)
}
