terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 6.0"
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

# Empty GCP_CREDENTIALS_FILE uses Application Default Credentials (gcloud auth application-default login)
provider "google" {
  project     = var.PROJECT_ID
  region      = var.MD_REGION
  credentials = var.GCP_CREDENTIALS_FILE != "" ? file(var.GCP_CREDENTIALS_FILE) : null
}

# Only used with DEPLOY_MDSS_RABBITMQ; the placeholder keeps deployments without RabbitMQ from needing a key
provider "cloudamqp" {
  apikey = var.CLOUDAMQP_API_KEY != "" ? var.CLOUDAMQP_API_KEY : "unused"
}
