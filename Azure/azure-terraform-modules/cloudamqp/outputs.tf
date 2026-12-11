# The machines read these outputs, so they start only after the broker configuration is applied
output "rabbitmq_uri" {
  value      = cloudamqp_instance.service.url
  sensitive  = true
  depends_on = [cloudamqp_rabbitmq_configuration.mdss]
}
output "rabbitmq_host" {
  value      = cloudamqp_instance.service.host
  depends_on = [cloudamqp_rabbitmq_configuration.mdss]
}
output "rabbitmq_username" {
  value      = local.parts[0]
  sensitive  = true
  depends_on = [cloudamqp_rabbitmq_configuration.mdss]
}
output "rabbitmq_password" {
  value      = local.parts[1]
  sensitive  = true
  depends_on = [cloudamqp_rabbitmq_configuration.mdss]
}
