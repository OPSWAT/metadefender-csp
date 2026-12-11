resource "google_compute_network" "vpc" {
  name                    = "${var.ENV_NAME}-vpc"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "subnet" {
  name          = "${var.ENV_NAME}-subnet"
  region        = var.MD_REGION
  network       = google_compute_network.vpc.id
  ip_cidr_range = cidrsubnet(var.VPC_CIDR, 4, 2)

  private_ip_google_access = true
}

resource "google_compute_firewall" "allow_mdss_port" {
  count         = var.DEPLOY_MDSS ? 1 : 0
  name          = "${var.ENV_NAME}-allow-mdss"
  network       = google_compute_network.vpc.name
  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["metadefender"]

  allow {
    protocol = "tcp"
    ports    = ["80", "443"]
  }
}

# Google health check probes
resource "google_compute_firewall" "allow_health_checks" {
  name          = "${var.ENV_NAME}-allow-health-checks"
  network       = google_compute_network.vpc.name
  source_ranges = ["35.191.0.0/16", "130.211.0.0/22"]
  target_tags   = ["metadefender"]

  allow {
    protocol = "tcp"
    ports    = ["80"]
  }
}

resource "google_compute_firewall" "allow_ssh" {
  name          = "${var.ENV_NAME}-allow-ssh"
  network       = google_compute_network.vpc.name
  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["metadefender"]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

# Outbound access for instances without a public IP (activation, engine updates, CloudAMQP)
resource "google_compute_router" "router" {
  name    = "${var.ENV_NAME}-router"
  region  = var.MD_REGION
  network = google_compute_network.vpc.id
}

resource "google_compute_router_nat" "nat" {
  name                               = "${var.ENV_NAME}-nat"
  router                             = google_compute_router.router.name
  region                             = var.MD_REGION
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
}

# Cloud SQL and Memorystore get private IPs from a range peered with Google's network
resource "google_compute_global_address" "private_services" {
  count         = var.DEPLOY_MDSS && (var.DEPLOY_MDSS_POSTGRES || var.DEPLOY_MDSS_REDIS) ? 1 : 0
  name          = "${var.ENV_NAME}-private-services"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 20
  network       = google_compute_network.vpc.id
}

resource "google_service_networking_connection" "private_services" {
  count                   = var.DEPLOY_MDSS && (var.DEPLOY_MDSS_POSTGRES || var.DEPLOY_MDSS_REDIS) ? 1 : 0
  network                 = google_compute_network.vpc.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_services[0].name]
}
