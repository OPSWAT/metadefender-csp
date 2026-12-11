# First-time setup values the startup script reads: the administrator account and the activation key

resource "random_password" "admin_password" {
  length           = 24
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2
  override_special = "!#*-_=+."
}

resource "random_pet" "name_suffix" {
  length = 2
}

resource "aws_secretsmanager_secret" "onboarding_secret" {
  name        = "${var.ENV_NAME}-mdss-onboarding_${random_pet.name_suffix.id}"
  description = "Administrator account and activation key for the first-time setup of Metadefender Storage Security"
}

resource "aws_secretsmanager_secret_version" "onboarding_secret_version" {
  secret_id = aws_secretsmanager_secret.onboarding_secret.id
  secret_string = jsonencode({
    userName      = var.MDSS_ADMIN_USER
    password      = random_password.admin_password.result
    email         = var.MDSS_ADMIN_EMAIL
    activationKey = var.MDSS_ACTIVATION_KEY
  })
}
