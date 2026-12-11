######### IAM Role for EC2 Secrets Manager Access Module #########

# This module creates IAM roles and policies for attaching to an EC2 instance, allowing access to AWS Secrets Manager.

resource "aws_iam_role" "ec2_secrets_manager_role" {
  name = "${var.ENV_NAME}-${var.APP_NAME}-ec2-secrets-manager-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })
}

# PostgreSQL policy

resource "aws_iam_policy" "secrets_manager_policy_mdss_postgres" {
  count       = var.DEPLOY_MDSS_POSTGRES ? 1 : 0
  name        = "${var.ENV_NAME}-${var.APP_NAME}-postgres-secrets-manager-policy"
  description = "Policy granting access to AWS Secrets Manager for MDSS PostgreSQL"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "secretsmanager:GetSecretValue",
          "secretsmanager:DescribeSecret"
        ]
        Effect   = "Allow"
        Resource = "${var.MDSS_POSTGRES_ARN}"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "attach_secrets_manager_policy_mdss_postgres" {
  count      = var.DEPLOY_MDSS_POSTGRES ? 1 : 0
  role       = aws_iam_role.ec2_secrets_manager_role.name
  policy_arn = aws_iam_policy.secrets_manager_policy_mdss_postgres[0].arn
}

# AmazonMQ policy

resource "aws_iam_policy" "secrets_manager_policy_mdss_amazonmq" {
  count       = var.DEPLOY_MDSS_AMAZONMQ ? 1 : 0
  name        = "${var.ENV_NAME}-${var.APP_NAME}-amazonmq-secrets-manager-policy"
  description = "Policy granting access to AWS Secrets Manager for MDSS AmazonMQ"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "secretsmanager:GetSecretValue",
          "secretsmanager:DescribeSecret"
        ]
        Effect   = "Allow"
        Resource = "${var.MDSS_AMAZONMQ_ARN}"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "attach_secrets_manager_policy_mdss_amazonmq" {
  count      = var.DEPLOY_MDSS_AMAZONMQ ? 1 : 0
  role       = aws_iam_role.ec2_secrets_manager_role.name
  policy_arn = aws_iam_policy.secrets_manager_policy_mdss_amazonmq[0].arn
}

# Elasticache policy

resource "aws_iam_policy" "secrets_manager_policy_mdss_elasticache" {
  count       = var.DEPLOY_MDSS_ELASTICACHE ? 1 : 0
  name        = "${var.ENV_NAME}-${var.APP_NAME}-elasticache-secrets-manager-policy"
  description = "Policy granting access to AWS Secrets Manager for MDSS Elasticache"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "secretsmanager:GetSecretValue",
          "secretsmanager:DescribeSecret"
        ]
        Effect   = "Allow"
        Resource = "${var.MDSS_ELASTICACHE_ARN}"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "attach_secrets_manager_policy_mdss_elasticache" {
  count      = var.DEPLOY_MDSS_ELASTICACHE ? 1 : 0
  role       = aws_iam_role.ec2_secrets_manager_role.name
  policy_arn = aws_iam_policy.secrets_manager_policy_mdss_elasticache[0].arn
}

# First-time setup policy

resource "aws_iam_policy" "secrets_manager_policy_mdss_onboarding" {
  count       = var.DEPLOY_MDSS_ONBOARDING ? 1 : 0
  name        = "${var.ENV_NAME}-${var.APP_NAME}-onboarding-secrets-manager-policy"
  description = "Policy granting access to AWS Secrets Manager for the MDSS first-time setup"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "secretsmanager:GetSecretValue",
          "secretsmanager:DescribeSecret"
        ]
        Effect   = "Allow"
        Resource = "${var.MDSS_ONBOARDING_ARN}"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "attach_secrets_manager_policy_mdss_onboarding" {
  count      = var.DEPLOY_MDSS_ONBOARDING ? 1 : 0
  role       = aws_iam_role.ec2_secrets_manager_role.name
  policy_arn = aws_iam_policy.secrets_manager_policy_mdss_onboarding[0].arn
}

# Health report policy

resource "aws_iam_policy" "instance_health_policy_mdss" {
  count       = var.HEALTH_REPORT_ASG_NAME != "" ? 1 : 0
  name        = "${var.ENV_NAME}-${var.APP_NAME}-instance-health-policy"
  description = "Policy letting an MDSS instance report itself unhealthy to its AutoScaling group"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action   = "autoscaling:SetInstanceHealth"
        Effect   = "Allow"
        Resource = "arn:aws:autoscaling:*:*:autoScalingGroup:*:autoScalingGroupName/${var.HEALTH_REPORT_ASG_NAME}"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "attach_instance_health_policy_mdss" {
  count      = var.HEALTH_REPORT_ASG_NAME != "" ? 1 : 0
  role       = aws_iam_role.ec2_secrets_manager_role.name
  policy_arn = aws_iam_policy.instance_health_policy_mdss[0].arn
}

resource "aws_iam_instance_profile" "ec2_instance_profile" {
  name = "${var.ENV_NAME}-${var.APP_NAME}-ec2-instance-profile"
  role = aws_iam_role.ec2_secrets_manager_role.name
}