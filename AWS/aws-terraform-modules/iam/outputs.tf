output "iam_role_arn" {
  description = "The ARN of the IAM role for EC2."
  value       = aws_iam_role.ec2_secrets_manager_role.arn
}

output "instance_profile_arn" {
  description = "The name of the IAM instance profile."
  value       = aws_iam_instance_profile.ec2_instance_profile.arn
  # Machines must not start before the role can read the secrets
  depends_on = [
    aws_iam_role_policy_attachment.attach_secrets_manager_policy_mdss_postgres,
    aws_iam_role_policy_attachment.attach_secrets_manager_policy_mdss_amazonmq,
    aws_iam_role_policy_attachment.attach_secrets_manager_policy_mdss_elasticache,
    aws_iam_role_policy_attachment.attach_secrets_manager_policy_mdss_onboarding,
    aws_iam_role_policy_attachment.attach_instance_health_policy_mdss,
  ]
}
