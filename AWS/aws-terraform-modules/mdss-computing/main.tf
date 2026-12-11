# MDSS machines: one EC2 instance, or an Auto Scaling group behind a Network Load Balancer. Core and ICAP use ../computing.
# Resource names are the ones ../computing used for MDSS, so deployments made before the split keep their state.

resource "aws_placement_group" "metadefender_group" {
  count    = var.AUTOSCALING ? 1 : 0
  name     = "metadefender-${var.ENV_NAME}-${var.APP_NAME}"
  strategy = "cluster"
}

data "aws_ami" "ami" {
  count       = var.AMI_ID == "" ? 1 : 0
  most_recent = true
  owners      = ["aws-marketplace"]

  filter {
    name   = "product-code"
    values = [var.PRODUCT_ID]
  }
}

locals {
  ami_id           = var.AMI_ID != "" ? var.AMI_ID : data.aws_ami.ami[0].id
  managed_services = var.DEPLOY_MDSS_POSTGRES || var.DEPLOY_MDSS_AMAZONMQ || var.DEPLOY_MDSS_ELASTICACHE
}

data "template_file" "mdss_user_data_script" {
  count = local.managed_services ? 1 : 0
  # Same keys as the snippet printed by 'mdss -c start -e'; DISABLED_SERVICES leaves the bundled containers out
  template = <<-EOT
    #!/bin/bash
    ENV_FILE=/etc/mdss/customer.env
    # The instance role's permissions can lag behind the instance start
    fetch_secret() {
      for _ in $(seq 1 60); do
        aws secretsmanager get-secret-value --secret-id "$1" --region ${var.MD_REGION} --query SecretString --output text && return 0
        sleep 5
      done
      echo "could not read secret $1" >&2; return 1
    }
    %{if var.AUTOSCALING && var.MDSS_REPLACE_UNHEALTHY}
    # Reports the instance to its AutoScaling group once /api/health has failed 3 times in a row;
    # installed before the secret reads, so an instance that cannot read them is replaced too
    cat > /usr/local/sbin/mdss-health-report <<'SCRIPT'
    #!/bin/bash
    F=/run/mdss-health-failures
    if curl -fs -o /dev/null -m 10 http://localhost:${var.APP_PORT}/api/health; then rm -f $F; exit 0; fi
    echo x >> $F
    [ "$(wc -l < $F)" -ge 3 ] || exit 0
    T=$(curl -fs -m 5 -X PUT -H 'X-aws-ec2-metadata-token-ttl-seconds: 60' http://169.254.169.254/latest/api/token)
    ID=$(curl -fs -m 5 -H "X-aws-ec2-metadata-token: $T" http://169.254.169.254/latest/meta-data/instance-id)
    aws autoscaling set-instance-health --region ${var.MD_REGION} --instance-id "$ID" --health-status Unhealthy
    SCRIPT
    chmod 755 /usr/local/sbin/mdss-health-report
    cat > /etc/systemd/system/mdss-health-report.service <<'UNIT'
    [Unit]
    Description=Report MDSS health to the AutoScaling group
    [Service]
    Type=oneshot
    ExecStart=/usr/local/sbin/mdss-health-report
    UNIT
    cat > /etc/systemd/system/mdss-health-report.timer <<'UNIT'
    [Timer]
    OnBootSec=300
    OnUnitActiveSec=30
    AccuracySec=1
    [Install]
    WantedBy=timers.target
    UNIT
    systemctl daemon-reload
    systemctl enable --now mdss-health-report.timer
    %{endif}
    echo "DISABLED_SERVICES=${join(",", compact([var.DEPLOY_MDSS_POSTGRES ? "postgres" : "", var.DEPLOY_MDSS_ELASTICACHE ? "redis" : "", var.DEPLOY_MDSS_AMAZONMQ ? "rabbitmq" : ""]))}" >> $ENV_FILE
    %{if var.DEPLOY_MDSS_POSTGRES}
    S=$(fetch_secret ${var.MDSS_POSTGRES_SECRET_ARN}) || exit 1
    echo "$S" | jq -r '"POSTGRES_PASSWORD=" + .password, "POSTGRESQL_URL=\"" + .postgresql_url + "\""' >> $ENV_FILE
    %{endif}
    %{if var.DEPLOY_MDSS_AMAZONMQ}
    S=$(fetch_secret ${var.MDSS_AMAZONMQ_SECRET_ARN}) || exit 1
    echo "$S" | jq -r '"RABBITMQ_HOST=" + .host, "RABBITMQ_PORT=" + (.port|tostring), "RABBITMQ_DEFAULT_USER=" + .username, "RABBITMQ_DEFAULT_PASS=" + .password, "RABBITMQ_URI=" + .uri' >> $ENV_FILE
    %{endif}
    %{if var.DEPLOY_MDSS_ELASTICACHE}
    S=$(fetch_secret ${var.MDSS_ELASTICACHE_SECRET_ARN}) || exit 1
    echo "$S" | jq -r '"CACHE_SERVICE_URI=" + .uri, "CACHE_SERVICE_URL=" + .host, "CACHE_SERVICE_PORT=" + (.port|tostring)' >> $ENV_FILE
    %{endif}
    # The image's mdss-firstboot.service starts MDSS on its own at first boot; let it finish first
    while [ "$(systemctl show -p ActiveState --value mdss-firstboot 2>/dev/null)" = activating ]; do sleep 5; done
    sudo docker rm -f $(docker ps -a -q)
    # A start that fails on a passing condition (the database refusing connections) is tried again
    started=""
    for _ in $(seq 1 20); do sudo mdss -c start && { started=1; break; }; sleep 30; done
    [ -n "$started" ] || { echo "MDSS did not start" >&2; exit 1; }
    touch /etc/mdss/finished_user_data
    %{if var.DEPLOY_MDSS_ONBOARDING}
    fetch_secret ${var.MDSS_ONBOARDING_SECRET_ARN} | jq -r '"MDSS_ADMIN_USER=" + (.userName|@sh), "MDSS_ADMIN_PASSWORD=" + (.password|@sh), "MDSS_ADMIN_EMAIL=" + (.email|@sh), "MDSS_ACTIVATION_KEY=" + (.activationKey|@sh)' > /etc/mdss/onboarding.env
    chmod 600 /etc/mdss/onboarding.env
    echo '${filebase64("${path.module}/mdss-onboarding.sh")}' | base64 -d > /usr/local/sbin/mdss-onboarding.sh
    chmod 700 /usr/local/sbin/mdss-onboarding.sh
    /usr/local/sbin/mdss-onboarding.sh /etc/mdss/onboarding.env
    %{endif}
  EOT
}

resource "aws_launch_template" "template" {
  name_prefix            = "${var.APP_NAME}-template"
  image_id               = local.ami_id
  instance_type          = var.INSTANCE_TYPE
  vpc_security_group_ids = [var.SG_ID]
  user_data              = local.managed_services ? base64encode(data.template_file.mdss_user_data_script[0].rendered) : null

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      encrypted   = true
      volume_size = 100 ## This has to be greater than the RAM memory to accommodate the total RAM for the instance type
    }
  }

  # The role reads the managed services' secrets
  iam_instance_profile {
    arn = local.managed_services ? var.MDSS_IAM_INSTANCE_PROFILE_ARN : null
  }
}

#### SINGLE EC2 ###

resource "aws_instance" "metadefender-instance" {
  count = var.AUTOSCALING ? 0 : 1

  subnet_id = var.PUBLIC ? var.PUB_SUBNET_IDS[0] : var.PRIV_SUBNET_IDS[0]
  launch_template {
    id      = aws_launch_template.template.id
    version = "$Latest"
  }
  tags = {
    Name = "${var.ENV_NAME}-${var.APP_NAME}-instance"
  }
}

resource "aws_eip" "metadefender_eip" {
  count = var.PUBLIC && var.AUTOSCALING != true ? 1 : 0
}

resource "aws_eip_association" "eip_assoc" {
  count         = var.PUBLIC && var.AUTOSCALING != true ? 1 : 0
  instance_id   = aws_instance.metadefender-instance[0].id
  allocation_id = aws_eip.metadefender_eip[0].id
  depends_on    = [aws_instance.metadefender-instance]
}

### Load Balancer for ASG

resource "aws_lb" "asg-lb" {
  count              = var.AUTOSCALING ? 1 : 0
  name               = "lb-${var.ENV_NAME}-${var.APP_NAME}"
  internal           = var.PUBLIC ? false : true
  load_balancer_type = "network"
  subnets            = var.PUBLIC ? var.PUB_SUBNET_IDS : var.PRIV_SUBNET_IDS
  security_groups    = [var.SG_ID]

  enable_deletion_protection = false
  # Every load balancer address reaches every healthy instance, whichever zone it is in
  enable_cross_zone_load_balancing = true

  tags = {
    Environment = "production"
  }
}

resource "aws_lb_target_group" "lb-target" {
  count    = var.AUTOSCALING ? 1 : 0
  name     = "lb-tgt-${var.APP_NAME}-${var.ENV_NAME}"
  port     = var.APP_PORT
  protocol = "TCP"
  vpc_id   = var.VPC_ID
  # Out of rotation after 3 failed checks (30 seconds), back in after 2
  health_check {
    path                = var.MDSS_LB_HEALTH_PATH
    matcher             = 200
    interval            = 10
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  stickiness {
    type    = "source_ip"
    enabled = true
  }
}

resource "aws_lb_listener" "alb-target-listener-core" {
  count             = var.AUTOSCALING ? 1 : 0
  load_balancer_arn = aws_lb.asg-lb[0].arn
  port              = var.APP_PORT
  protocol          = "TCP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.lb-target[0].arn
  }
}

### ASG ###

resource "aws_autoscaling_group" "asg" {
  count                     = var.AUTOSCALING ? 1 : 0
  name                      = "${var.ENV_NAME}-${var.APP_NAME}-asg"
  max_size                  = var.ASG_MAX_SIZE
  min_size                  = var.ASG_MIN_SIZE
  health_check_grace_period = var.MDSS_HEALTH_GRACE_PERIOD
  health_check_type         = "EC2"
  desired_capacity          = var.ASG_DESIRED_CAPACITY
  force_delete              = true
  vpc_zone_identifier       = var.PRIV_SUBNET_IDS
  target_group_arns         = [aws_lb_target_group.lb-target[0].arn]
  # Start a replacement as soon as AWS signals that a Spot instance is at risk
  capacity_rebalance = var.MDSS_SPOT_ENABLED

  dynamic "launch_template" {
    for_each = var.MDSS_SPOT_ENABLED ? [] : [1]
    content {
      id      = aws_launch_template.template.id
      version = "$Latest"
    }
  }

  # On-Demand for the first MDSS_ON_DEMAND_BASE instances, Spot for every instance above them
  dynamic "mixed_instances_policy" {
    for_each = var.MDSS_SPOT_ENABLED ? [1] : []
    content {
      instances_distribution {
        on_demand_base_capacity                  = var.MDSS_ON_DEMAND_BASE
        on_demand_percentage_above_base_capacity = 0
        spot_allocation_strategy                 = "price-capacity-optimized"
      }
      launch_template {
        launch_template_specification {
          launch_template_id = aws_launch_template.template.id
          version            = "$Latest"
        }
        dynamic "override" {
          for_each = var.MDSS_SPOT_INSTANCE_TYPES
          content {
            instance_type = override.value
          }
        }
      }
    }
  }

  instance_maintenance_policy {
    min_healthy_percentage = 90
    max_healthy_percentage = 120
  }

  dynamic "warm_pool" {
    for_each = var.WARM_POOL_ENABLED ? [1] : []
    content {
      pool_state                  = "Stopped"
      min_size                    = 0
      max_group_prepared_capacity = -1

      instance_reuse_policy {
        reuse_on_scale_in = true
      }
    }
  }

  timeouts {
    delete = "15m"
  }
}
