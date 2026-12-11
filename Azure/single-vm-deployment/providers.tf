terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.40, < 5.0"
    }
    random = {
      source = "hashicorp/random"
    }
    cloudamqp = {
      source  = "cloudamqp/cloudamqp"
      version = "~> 1.32"
    }
  }
}

provider "azurerm" {
  features {}
}

# Only used with DEPLOY_MDSS_RABBITMQ; the placeholder keeps deployments without RabbitMQ from needing a key
provider "cloudamqp" {
  apikey = var.CLOUDAMQP_API_KEY != "" ? var.CLOUDAMQP_API_KEY : "unused"
}
