# MDSS machines: one Linux VM, or a scale set behind a load balancer. Core and ICAP use ../computing.
# Resource names are the ones ../computing used for MDSS, so deployments made before the split keep their state.

resource "azurerm_public_ip" "publicIp" {
  count               = var.PUBLIC_ENVIRONMENT ? 1 : 0
  name                = "${var.APP_NAME}-public-ip"
  location            = var.MD_REGION
  resource_group_name = var.RG_NAME
  allocation_method   = "Static"
  tags                = var.TAGS
}

data "template_file" "mdss_user_data_script" {
  count = nonsensitive(length(var.MDSS_SETTINGS)) > 0 ? 1 : 0
  # The quoted heredoc keeps passwords and keys away from shell expansion
  template = <<-EOT
    #!/bin/bash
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
    %{if nonsensitive(length(var.MDSS_ONBOARDING)) > 0}
    install -m 600 /dev/null /etc/mdss/onboarding.env
    cat >> /etc/mdss/onboarding.env <<'MDSS_ONBOARDING'
    ${join("\n", [for k, v in var.MDSS_ONBOARDING : "${k}='${replace(v, "'", "'\\''")}'"])}
    MDSS_ONBOARDING
    echo '${filebase64("${path.module}/mdss-onboarding.sh")}' | base64 -d > /usr/local/sbin/mdss-onboarding.sh
    chmod 700 /usr/local/sbin/mdss-onboarding.sh
    /usr/local/sbin/mdss-onboarding.sh /etc/mdss/onboarding.env
    %{endif}
  EOT
}

locals {
  # The MDSS image runs custom data through cloud-init; nothing on it reads user data
  custom_data = nonsensitive(length(var.MDSS_SETTINGS)) > 0 ? base64encode(data.template_file.mdss_user_data_script[0].rendered) : null
}

### AUTOSCALING
resource "azurerm_lb" "vmss" {
  count               = var.AUTOSCALING ? 1 : 0
  name                = "${var.APP_NAME}-vmss-lb"
  location            = var.MD_REGION
  resource_group_name = var.RG_NAME

  frontend_ip_configuration {
    name                          = var.PUBLIC_ENVIRONMENT ? "PublicIPAddress" : "PrivateIPAddress"
    public_ip_address_id          = var.PUBLIC_ENVIRONMENT ? azurerm_public_ip.publicIp[0].id : ""
    private_ip_address_allocation = "Dynamic"
  }

  tags = var.TAGS
}

resource "azurerm_lb_backend_address_pool" "bpepool" {
  count           = var.AUTOSCALING ? 1 : 0
  loadbalancer_id = azurerm_lb.vmss[0].id
  name            = "BackEndAddressPool"
}

resource "azurerm_lb_probe" "vmss" {
  count           = var.AUTOSCALING ? 1 : 0
  loadbalancer_id = azurerm_lb.vmss[0].id
  name            = "${var.APP_NAME}-running-probe"
  request_path    = var.MDSS_LB_HEALTH_PATH
  protocol        = "Http"
  port            = var.APP_PORT
  # Out of rotation after 3 failed checks (30 seconds)
  interval_in_seconds = 10
  number_of_probes    = 3
}

resource "azurerm_lb_rule" "lbnatrule" {
  count                          = var.AUTOSCALING ? 1 : 0
  loadbalancer_id                = azurerm_lb.vmss[0].id
  name                           = "http"
  protocol                       = "Tcp"
  load_distribution              = "SourceIP"
  frontend_port                  = var.APP_PORT
  backend_port                   = var.APP_PORT
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.bpepool[0].id]
  frontend_ip_configuration_name = var.PUBLIC_ENVIRONMENT ? "PublicIPAddress" : "PrivateIPAddress"
  probe_id                       = azurerm_lb_probe.vmss[0].id
}

resource "azurerm_orchestrated_virtual_machine_scale_set" "Vmss" {
  count                       = var.AUTOSCALING ? 1 : 0
  name                        = "${var.APP_NAME}-vmscaleset"
  location                    = var.MD_REGION
  resource_group_name         = var.RG_NAME
  platform_fault_domain_count = 1
  sku_name                    = var.INSTANCE_TYPE
  instances                   = var.NUMBER_INSTANCES
  # Regular priority for the first ON_DEMAND_BASE instances, Spot for every instance above them
  priority        = var.SPOT_ENABLED ? "Spot" : "Regular"
  eviction_policy = var.SPOT_ENABLED ? "Delete" : null

  os_profile {
    custom_data = local.custom_data
    linux_configuration {
      admin_username                  = "mdadmin"
      admin_password                  = var.VM_PWD
      disable_password_authentication = false
    }
  }

  # IMAGE_ID is your own image; without it the scale set uses the Marketplace image and its plan
  source_image_id = var.IMAGE_ID != "" ? var.IMAGE_ID : null

  dynamic "plan" {
    for_each = var.IMAGE_ID != "" ? [] : [1]
    content {
      name      = var.SKU
      product   = var.OFFER_PRODUCT
      publisher = "opswatinc1619007967290"
    }
  }

  dynamic "source_image_reference" {
    for_each = var.IMAGE_ID != "" ? [] : [1]
    content {
      publisher = "opswatinc1619007967290"
      offer     = var.OFFER_PRODUCT
      sku       = var.SKU
      version   = "latest"
    }
  }

  os_disk {
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 150
    caching              = "ReadWrite"
  }

  network_interface {
    name                      = "${var.APP_NAME}-nic"
    primary                   = true
    network_security_group_id = var.NSG_ID

    ip_configuration {
      name                                   = "IPConfiguration"
      subnet_id                              = var.SUBNET_ID
      load_balancer_backend_address_pool_ids = [azurerm_lb_backend_address_pool.bpepool[0].id]
      primary                                = true
    }
  }

  # Replace a machine whose API gateway stopped (/api/health); the load balancer probe handles readiness
  extension {
    name      = "HealthExtension"
    publisher = "Microsoft.ManagedServices"
    type      = "ApplicationHealthLinux"
    # 1.0 reads the status code; 2.0 also needs a response body MDSS does not send
    type_handler_version = "1.0"
    settings = jsonencode({
      protocol          = "http"
      port              = var.APP_PORT
      requestPath       = "/api/health"
      intervalInSeconds = 30
      numberOfProbes    = 3
    })
  }

  dynamic "priority_mix" {
    for_each = var.SPOT_ENABLED ? [1] : []
    content {
      base_regular_count            = var.ON_DEMAND_BASE
      regular_percentage_above_base = 0
    }
  }

  automatic_instance_repair {
    enabled      = true
    grace_period = "PT30M"
  }

  tags = var.TAGS

  lifecycle {
    ignore_changes = [
      tags,
      instances
    ]
  }
}

## SINGLE VM

resource "azurerm_network_interface" "nic" {
  count               = var.AUTOSCALING ? 0 : 1
  name                = "${var.APP_NAME}-nic"
  location            = var.MD_REGION
  resource_group_name = var.RG_NAME

  ip_configuration {
    name                          = var.PUBLIC_ENVIRONMENT ? "PublicIPAddress" : "PrivateIPAddress"
    public_ip_address_id          = var.PUBLIC_ENVIRONMENT ? azurerm_public_ip.publicIp[0].id : ""
    private_ip_address_allocation = "Dynamic"
    subnet_id                     = var.SUBNET_ID
  }

  tags = var.TAGS
}

resource "azurerm_linux_virtual_machine" "singlevm" {
  count                 = var.AUTOSCALING ? 0 : 1
  name                  = "${var.RG_NAME}-${var.APP_NAME}-vm"
  location              = var.MD_REGION
  resource_group_name   = var.RG_NAME
  network_interface_ids = [azurerm_network_interface.nic[0].id]
  size                  = var.INSTANCE_TYPE

  admin_username                  = "mdadmin"
  admin_password                  = var.VM_PWD
  disable_password_authentication = false
  custom_data                     = local.custom_data

  plan {
    name      = var.SKU
    product   = var.OFFER_PRODUCT
    publisher = "opswatinc1619007967290"
  }

  source_image_reference {
    publisher = "opswatinc1619007967290"
    offer     = var.OFFER_PRODUCT
    sku       = var.SKU
    version   = "latest"
  }

  os_disk {
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 150
    caching              = "ReadWrite"
  }

  tags = var.TAGS
}
