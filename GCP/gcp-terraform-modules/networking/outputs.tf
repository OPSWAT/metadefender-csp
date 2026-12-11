output "VPC_ID" {
  value = google_compute_network.vpc.id
}
output "SUBNET_ID" {
  value = google_compute_subnetwork.subnet.id
}
