# AWS CSP Automations #

This folder contains the different options to create AWS resources, using Terraform, needed to deploy MetaDefender Core, MetaDefender ICAP Server and Metadefender Storage Security

<!-- TABLE OF CONTENTS -->
<details>
  <summary>Table of Contents</summary>
  <ol>
    <li>
      <a href="#supported-deploymnet-options-per-product">Supported Deployment Options per Product</a>
    </li>
    <li>
      <a href="#prerequisites">Prerequisites</a>
    </li>
    <li><a href="#licensing-management-options">Licensing management options</a></li>
    <li><a href="#database-configuration-options">Database configuration options</a></li>
    <li><a href="#setting-up-deployment-variables">Setting up deployment variables</a></li>
    <li><a href="#deploying-resources">Deploying resources</a></li>
    <li><a href="#how-to-run-tests">How to run tests</a></li>
    <li><a href="#destroying-resources">Destroying resources</a></li>
  </ol>
</details>

## Supported Deployment Options per Product

This terraform project supports 2 types of deployments in AWS

- Single EC2 instance (MetaDefender Core, MetaDefender ICAP Server and MetaDefender Storage Security)
- AutoScaling Groups (MetaDefender Core, MetaDefender ICAP Server and MetaDefender Storage Security)
- AWS Built-in package for MetaDefender Storage Security: CloudFormation hub and spoke with an Organizations StackSet for multi-account S3 protection, see [built-in/README.md](built-in/README.md)

<p align="right">(<a href="#top">back to top</a>)</p>

## Prerequisites

- [Terraform installed](https://developer.hashicorp.com/terraform/tutorials/aws-get-started/install-cli)
- [AWS credentials set up for Terraform](https://registry.terraform.io/providers/hashicorp/aws/latest/docs#authentication-and-configuration)

<p align="right">(<a href="#top">back to top</a>)</p>

## Licensing management options

It is needed an activation for each MetaDefender instance deployed. There are 2 ways to manage the license automatically

- Passing the LICENSE_KEY and APIKEY through environment variables to each of the instances (Supported in single EC2 and Autoscaling deployments, set them up in terraform.tfvars of each deployment type folder)
- Triggering a Lambda function based on AutoScaling group events. (Supported for Autoscaling deployments of MetaDefender Core and MetaDefender ICAP Server)

<p align="right">(<a href="#top">back to top</a>)</p>

## Database configuration options

MetaDefender Core and MetaDefender ICAP Server are deployed using a local database for each instance deployed.

MetaDefender Storage Security can use AWS managed services instead of the PostgreSQL, Redis and RabbitMQ that run on the instance:

| Variable | AWS service |
| --- | --- |
| `DEPLOY_MDSS_POSTGRES` | Amazon RDS for PostgreSQL 17, with the `MDSS` database |
| `DEPLOY_MDSS_ELASTICACHE` | Amazon ElastiCache for Redis 7, TLS and AUTH |
| `DEPLOY_MDSS_AMAZONMQ` | Amazon MQ for RabbitMQ (AMQPS) |

The connection details are stored in AWS Secrets Manager. On first boot, the instance reads them and adds them to `/etc/mdss/customer.env`, with `DISABLED_SERVICES` listing the services it no longer runs, then starts MDSS.

### MDSS group scaling and first-time setup

Every MDSS instance in the AutoScaling group runs all MDSS services, and they share the PostgreSQL, Redis and RabbitMQ above, so set all three variables to `true`.

- **First-time setup.** Set `MDSS_ACTIVATION_KEY` and `MDSS_ADMIN_EMAIL`. The first instance waits for MDSS, registers the administrator (`MDSS_ADMIN_USER`, with a generated password in the `MDSS_ADMIN_PASSWORD` output), accepts the EULA, activates the license online and finishes onboarding through the MDSS API (`mdss-onboarding.sh`, log in `/var/log/mdss-onboarding.log`). Later instances find the setup in the shared database and only start MDSS. MetaDefender Core is not needed for this; add it later in the web interface. Leave the key empty to set MDSS up in the web interface instead.
- **One license for the AutoScaling group.** The license is stored in the shared database, so one activation covers every instance. Never deactivate it when an instance is removed: that unlicenses all of them.
- **Size.** The AutoScaling group keeps a fixed number of instances, `MDSS_INSTANCES`. Start with 1, which runs the first-time setup, then raise it and apply again. There is no scaling policy: the MDSS services already adjust their own concurrency to the CPU and memory they have, so CPU use stays high whenever there is work and says nothing about whether another instance would help. Add instances when the services report CPU or memory as their limit (`/api/healthz`, administrators only); when MetaDefender Core is the limit, more MDSS instances do not scan faster.
- **Health checks.** The load balancer checks `MDSS_LB_HEALTH_PATH` every 10 seconds: `/api/readyz` from MDSS 4.7.0, `/api/health` on older images. An instance leaves rotation after 3 failed checks (30 seconds) and returns after 2 successful ones. Cross-zone load balancing is on, so the remaining instances keep serving every client when one zone has no healthy instance.
- **Replacement.** The group replaces an instance when EC2 reports it unhealthy, or when MDSS on it stopped answering: each instance checks its own `/api/health` every 30 seconds and, after 3 failures in a row, reports itself unhealthy to the group (`MDSS_REPLACE_UNHEALTHY`). A new instance has `MDSS_HEALTH_GRACE_PERIOD` seconds to start MDSS before this applies. The group does not use the load balancer's check for replacement, so an outage of a shared service takes instances out of rotation but never replaces every instance at once. Before you stop MDSS on an instance on purpose, stop the report with `systemctl stop mdss-health-report.timer`. Instances already running when `MDSS_REPLACE_UNHEALTHY` is turned on get the report only once they are replaced: set `MDSS_AMI_ID` to the image they run, so the group keeps one MDSS version, then replace them, for example with an instance refresh.
- **Spot.** Off by default. With `MDSS_SPOT_ENABLED = true` the first `MDSS_ON_DEMAND_BASE` instances stay On-Demand and every instance above them runs on Spot capacity; the group starts a replacement as soon as AWS signals that a Spot instance is at risk. List several instance types in `MDSS_SPOT_INSTANCE_TYPES` to make capacity easier to find. Every instance runs all MDSS services, so keep at least one instance off Spot. When a Spot instance is reclaimed, the scans waiting or in progress on it are picked up by the remaining instances, and a remediation in progress on it can be reported as Failed.
- **Sessions.** The load balancer keeps each client on one instance (client IP affinity), which the MDSS web interface needs.
- **Upgrades.** Never run two MDSS versions against the same database: scale to 0, change the image, then scale back up so one instance runs the migrations first.

<p align="right">(<a href="#top">back to top</a>)</p>

## Setting up deployment variables

Go to the terraform.tfvars of each deployment folder (single-ec2 or autoscaling-group)

<p align="right">(<a href="#top">back to top</a>)</p>

## Deploying resources

`terraform apply`

<p align="right">(<a href="#top">back to top</a>)</p>

## Destroying resources

`terraform destroy`

<p align="right">(<a href="#top">back to top</a>)</p>
