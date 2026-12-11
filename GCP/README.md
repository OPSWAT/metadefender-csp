# GCP Deployment for MetaDefender Storage Security

This folder contains Terraform to deploy **MetaDefender Storage Security (MDSS)** on Google Cloud, from the image published in the Google Cloud Marketplace, either as a single VM or as a regional **Managed Instance Group (MIG)** behind a load balancer.

## Folder Structure

- `single-compute-engine/` – a single Compute Engine VM running MDSS.
- `instance-group-deployment/` – a regional MIG of MDSS VMs behind a passthrough network load balancer, with health checks and auto-healing.
- `gcp-terraform-modules/` – modules shared by both: networking, computing, Cloud SQL, Memorystore and CloudAMQP.

## Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/install) 1.5 or newer and the [gcloud CLI](https://cloud.google.com/sdk/docs/install).
- A project with billing and these APIs enabled:

  ```bash
  gcloud services enable compute.googleapis.com sqladmin.googleapis.com redis.googleapis.com \
         servicenetworking.googleapis.com --project <PROJECT_ID>
  ```

- Credentials: a service account key in `GCP_CREDENTIALS_FILE`, or Application Default Credentials (`gcloud auth application-default login`). The identity needs `roles/compute.admin`, `roles/cloudsql.admin`, `roles/redis.admin` and `roles/servicenetworking.networksAdmin`. The Editor role is not enough: it lacks `servicenetworking.services.addPeering`, which the private IPs of Cloud SQL and Memorystore need.
- The MDSS image from the Google Cloud Marketplace. The images are published in the `opswat-public` project, in the `mdss-marketplace-final` family. With `MDSS_IMAGE` empty, the first `terraform apply` takes the most recently published image, shows it in the `MDSS_IMAGE` output and keeps it on later runs. To use another image, set `MDSS_IMAGE`, for example `projects/opswat-public/global/images/mdss-marketplace-debian-13-4611-20261015-1316` (MDSS 4.6.1). On a deployment made with `MDSS_IMAGE` set, keep it set. Emptying it later is an image change: it recreates a single VM on a new disk, and in a group every new or replaced instance starts the newer image next to the older ones. Change images as **Upgrades** below describes.
- For RabbitMQ on CloudAMQP: a [CloudAMQP](https://customer.cloudamqp.com/) API key in `CLOUDAMQP_API_KEY`.

## Managed services

| Variable | Service |
| --- | --- |
| `DEPLOY_MDSS_POSTGRES` | Cloud SQL for PostgreSQL 17, Enterprise edition, on a private IP, with the `MDSS` database |
| `DEPLOY_MDSS_REDIS` | Memorystore for Redis 7.2, Standard tier, on a private IP, AUTH enabled |
| `DEPLOY_MDSS_RABBITMQ` | RabbitMQ on CloudAMQP (AMQPS). Google Cloud has no managed AMQP 0-9-1 broker. The broker is in `MD_REGION` unless `MDSS_CLOUDAMQP_REGION` names another, as `<cloud>::<region>`, for example `azure-arm::germanywestcentral` |

Cloud SQL and Memorystore get private IPs from a range peered with Google's network (private services access). VMs without a public IP reach the internet through Cloud NAT.

On first boot the VM startup script adds the connection details to `/etc/mdss/customer.env`, with `DISABLED_SERVICES` listing the services it no longer runs, then starts MDSS. The details travel in the instance metadata, so restrict who can read the instance configuration.

## MDSS group scaling and first-time setup

Every MDSS instance in the MIG runs all MDSS services, and they share the PostgreSQL, Redis and RabbitMQ above, so set all three variables to `true`.

- **First-time setup.** Set `MDSS_ACTIVATION_KEY` and `MDSS_ADMIN_EMAIL`. The first instance waits for MDSS, registers the administrator (`MDSS_ADMIN_USER`, with a generated password in the `MDSS_ADMIN_PASSWORD` output), accepts the EULA, activates the license online and finishes onboarding through the MDSS API (`mdss-onboarding.sh`, log in `/var/log/mdss-onboarding.log`). Later instances find the setup in the shared database and only start MDSS. MetaDefender Core is not needed for this; add it later in the web interface. Leave the key empty to set MDSS up in the web interface instead.
- **One license for the MIG.** The license is stored in the shared database, so one activation covers every instance. Never deactivate it when an instance is removed: that unlicenses all of them.
- **Size.** The MIG keeps a fixed number of instances, `NUMBER_INSTANCES_MDSS`. Start with 1, which runs the first-time setup, then raise it and apply again. There is no scaling policy: the MDSS services already adjust their own concurrency to the CPU and memory they have, so CPU use stays high whenever there is work and says nothing about whether another instance would help. Add instances when the services report CPU or memory as their limit (`/api/healthz`, administrators only); when MetaDefender Core is the limit, more MDSS instances do not scan faster.
- **Health checks.** The load balancer checks `MDSS_LB_HEALTH_PATH` every 10 seconds: `/api/readyz` from MDSS 4.7.0, `/api/health` on older images. An instance leaves rotation after 3 failed checks (30 seconds) and returns after 2 successful ones.
- **Replacement.** Auto-healing uses a separate check on `/api/health`, every 30 seconds, and replaces an instance after 3 failures in a row, but not during its first 15 minutes. An outage of a shared service therefore takes instances out of rotation but never replaces every instance at once.
- **Spot.** Off by default. `SPOT_INSTANCES_MDSS` adds that many Spot VMs in a second MIG behind the same load balancer; the instances of `NUMBER_INSTANCES_MDSS` stay on standard capacity. Every instance runs all MDSS services, so keep at least one instance off Spot. Spot instances never run the first-time setup, so they cannot activate the license a second time. When a Spot instance is reclaimed, the scans waiting or in progress on it are picked up by the remaining instances, and a remediation in progress on it can be reported as Failed.
- **Sessions.** The load balancer keeps each client on one instance (client IP affinity), which the MDSS web interface needs.
- **Upgrades.** Never run two MDSS versions against the same database: scale to 0, set `MDSS_IMAGE` to the new image, then scale back up so one instance runs the migrations first.

## Usage

```bash
cd single-compute-engine/        # or instance-group-deployment/
# Update terraform.tfvars: PROJECT_ID, MDSS_IMAGE and the DEPLOY_MDSS_* flags
terraform init
terraform plan
terraform apply
```

Then open the web interface on the VM's public IP (`MDSS_PUBLIC_IP`) or the load balancer IP (`MDSS_LB_IP`). Without `MDSS_ACTIVATION_KEY`, activate the license there; then add your MetaDefender Core instance and your first storage.

## Sizing

The defaults follow the MDSS General System Requirements for an advanced deployment: Cloud SQL `db-custom-16-32768` (16 vCPU, 32 GB) with 380 GB of disk that grows automatically, and 6 GB of Memorystore. All resources are billed while they exist.

## Destroying resources

```bash
terraform destroy
```
