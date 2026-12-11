data "google_compute_image" "latest" {
  count   = var.IMAGE == "" ? 1 : 0
  family  = var.IMAGE_FAMILY
  project = var.IMAGE_PROJECT
}

# Looked up for the first apply and then kept, so a newer image never replaces a running VM or mixes versions in a group
resource "terraform_data" "image" {
  count = var.IMAGE == "" ? 1 : 0
  input = data.google_compute_image.latest[0].self_link

  lifecycle {
    ignore_changes = [input]
  }
}

locals {
  image = var.IMAGE != "" ? var.IMAGE : terraform_data.image[0].output
}

locals {
  mdss_external = var.DEPLOY_MDSS && length(var.MDSS_SETTINGS) > 0

  # GCP runs the startup script on every boot: each marker is written only once its step succeeded,
  # so a failed start or setup is tried again at the next boot.
  # The quoted heredocs keep passwords and keys away from shell expansion.
  start_script      = <<-EOT
    #!/bin/bash
    if [ ! -f /etc/mdss/finished_user_data ]; then
    cat >> /etc/mdss/customer.env <<'MDSS_SETTINGS'
    ${join("\n", [for k, v in var.MDSS_SETTINGS : "${k}=${v}"])}
    MDSS_SETTINGS
    # The image's mdss-firstboot.service starts MDSS on its own at first boot; let it finish first
    while [ "$(systemctl show -p ActiveState --value mdss-firstboot 2>/dev/null)" = activating ]; do sleep 5; done
    sudo docker rm -f $(docker ps -a -q)
    # A start that fails on a passing condition (the database refusing connections) is tried again
    started=""
    for _ in $(seq 1 20); do sudo mdss -c start && { started=1; break; }; sleep 30; done
    [ -n "$started" ] || { echo "MDSS did not start" >&2; exit 1; }
    touch /etc/mdss/finished_user_data
    fi
  EOT
  onboarding_script = <<-EOT
    if [ ! -f /etc/mdss/finished_onboarding ]; then
    install -m 600 /dev/null /etc/mdss/onboarding.env
    cat >> /etc/mdss/onboarding.env <<'MDSS_ONBOARDING'
    ${join("\n", [for k, v in var.MDSS_ONBOARDING : "${k}='${replace(v, "'", "'\\''")}'"])}
    MDSS_ONBOARDING
    echo '${filebase64("${path.module}/mdss-onboarding.sh")}' | base64 -d > /usr/local/sbin/mdss-onboarding.sh
    chmod 700 /usr/local/sbin/mdss-onboarding.sh
    /usr/local/sbin/mdss-onboarding.sh /etc/mdss/onboarding.env && touch /etc/mdss/finished_onboarding
    fi
  EOT
  startup_script    = "${local.start_script}\n${length(var.MDSS_ONBOARDING) > 0 ? "${local.onboarding_script}\n" : ""}"

  metadata = local.mdss_external ? { startup-script = local.startup_script } : {}
  # Spot machines never run the first-time setup, so they cannot race the first standard machine for the license
  spot_metadata = local.mdss_external ? { startup-script = "${local.start_script}\n" } : {}
}

#### SINGLE VM ####

resource "google_compute_instance" "metadefender_instance" {
  count        = var.AUTOSCALING ? 0 : 1
  name         = "${var.ENV_NAME}-${var.APP_NAME}-instance"
  machine_type = var.INSTANCE_TYPE
  zone         = var.MD_ZONE
  tags         = ["metadefender"]
  metadata     = local.metadata

  boot_disk {
    initialize_params {
      image = local.image
      size  = var.DISK_SIZE_GB
      type  = "pd-ssd"
    }
  }

  network_interface {
    subnetwork = var.SUBNET_ID
    dynamic "access_config" {
      for_each = var.PUBLIC ? [1] : []
      content {}
    }
  }
}

#### MANAGED INSTANCE GROUP ####

resource "google_compute_instance_template" "template" {
  count        = var.AUTOSCALING ? 1 : 0
  name_prefix  = "${var.ENV_NAME}-${var.APP_NAME}-"
  machine_type = var.INSTANCE_TYPE
  tags         = ["metadefender"]
  metadata     = local.metadata

  disk {
    source_image = local.image
    disk_size_gb = var.DISK_SIZE_GB
    disk_type    = "pd-ssd"
    boot         = true
    auto_delete  = true
  }

  network_interface {
    subnetwork = var.SUBNET_ID
  }

  lifecycle {
    create_before_destroy = true
  }
}

# Autohealing: replace a machine whose API gateway stopped. Readiness is the load balancer's check below.
resource "google_compute_region_health_check" "health" {
  count               = var.AUTOSCALING ? 1 : 0
  name                = "${var.ENV_NAME}-${var.APP_NAME}-health"
  region              = var.MD_REGION
  check_interval_sec  = 30
  timeout_sec         = 10
  unhealthy_threshold = 3

  http_health_check {
    port         = var.APP_PORT
    request_path = "/api/health"
  }
}

# Load balancer: send traffic only to machines that can serve (MDSS 4.7.0 and later)
resource "google_compute_region_health_check" "ready" {
  count               = var.AUTOSCALING ? 1 : 0
  name                = "${var.ENV_NAME}-${var.APP_NAME}-ready"
  region              = var.MD_REGION
  check_interval_sec  = 10
  timeout_sec         = 5
  unhealthy_threshold = 3
  healthy_threshold   = 2

  http_health_check {
    port         = var.APP_PORT
    request_path = var.LB_HEALTH_PATH
  }
}

resource "google_compute_region_instance_group_manager" "mig" {
  count              = var.AUTOSCALING ? 1 : 0
  name               = "${var.ENV_NAME}-${var.APP_NAME}-mig"
  region             = var.MD_REGION
  base_instance_name = "${var.ENV_NAME}-${var.APP_NAME}"
  target_size        = var.NUMBER_INSTANCES

  version {
    instance_template = google_compute_instance_template.template[0].id
  }

  named_port {
    name = "http"
    port = var.APP_PORT
  }

  auto_healing_policies {
    health_check      = google_compute_region_health_check.health[0].id
    initial_delay_sec = 900
  }
}

# Spot machines run in a group of their own, beside the standard one and behind the same load balancer
resource "google_compute_instance_template" "spot" {
  count        = var.AUTOSCALING && var.SPOT_INSTANCES > 0 ? 1 : 0
  name_prefix  = "${var.ENV_NAME}-${var.APP_NAME}-spot-"
  machine_type = var.INSTANCE_TYPE
  tags         = ["metadefender"]
  metadata     = local.spot_metadata

  disk {
    source_image = local.image
    disk_size_gb = var.DISK_SIZE_GB
    disk_type    = "pd-ssd"
    boot         = true
    auto_delete  = true
  }

  network_interface {
    subnetwork = var.SUBNET_ID
  }

  scheduling {
    provisioning_model          = "SPOT"
    preemptible                 = true
    automatic_restart           = false
    instance_termination_action = "DELETE"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "google_compute_region_instance_group_manager" "spot" {
  count              = var.AUTOSCALING && var.SPOT_INSTANCES > 0 ? 1 : 0
  name               = "${var.ENV_NAME}-${var.APP_NAME}-spot-mig"
  region             = var.MD_REGION
  base_instance_name = "${var.ENV_NAME}-${var.APP_NAME}-spot"
  target_size        = var.SPOT_INSTANCES

  version {
    instance_template = google_compute_instance_template.spot[0].id
  }

  named_port {
    name = "http"
    port = var.APP_PORT
  }

  auto_healing_policies {
    health_check      = google_compute_region_health_check.health[0].id
    initial_delay_sec = 900
  }
}

# Passthrough network load balancer, the GCP equivalent of the AWS NLB and the Azure load balancer
resource "google_compute_region_backend_service" "backend" {
  count                 = var.AUTOSCALING ? 1 : 0
  name                  = "${var.ENV_NAME}-${var.APP_NAME}-backend"
  region                = var.MD_REGION
  protocol              = "TCP"
  load_balancing_scheme = var.PUBLIC ? "EXTERNAL" : "INTERNAL"
  session_affinity      = "CLIENT_IP"
  health_checks         = [google_compute_region_health_check.ready[0].id]

  backend {
    group          = google_compute_region_instance_group_manager.mig[0].instance_group
    balancing_mode = "CONNECTION"
  }

  dynamic "backend" {
    for_each = google_compute_region_instance_group_manager.spot
    content {
      group          = backend.value.instance_group
      balancing_mode = "CONNECTION"
    }
  }
}

resource "google_compute_forwarding_rule" "lb" {
  count                 = var.AUTOSCALING ? 1 : 0
  name                  = "${var.ENV_NAME}-${var.APP_NAME}-lb"
  region                = var.MD_REGION
  load_balancing_scheme = var.PUBLIC ? "EXTERNAL" : "INTERNAL"
  ip_protocol           = "TCP"
  ports                 = [tostring(var.APP_PORT)]
  backend_service       = google_compute_region_backend_service.backend[0].id
  subnetwork            = var.PUBLIC ? null : var.SUBNET_ID
}
