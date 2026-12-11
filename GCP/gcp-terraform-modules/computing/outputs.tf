output "PUBLIC_IP" {
  value = var.AUTOSCALING ? "" : (var.PUBLIC ? google_compute_instance.metadefender_instance[0].network_interface[0].access_config[0].nat_ip : "")
}
output "PRIVATE_IP" {
  value = var.AUTOSCALING ? "" : google_compute_instance.metadefender_instance[0].network_interface[0].network_ip
}
output "LB_IP" {
  value = var.AUTOSCALING ? google_compute_forwarding_rule.lb[0].ip_address : ""
}
output "IMAGE" {
  value = local.image
}
