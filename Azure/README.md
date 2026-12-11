# 🟦 Azure Deployment for MetaDefender (Core / ICAP / Storage Security)

This folder contains Terraform and scripts to deploy **MetaDefender** on Azure using either a single VM or an auto-scaling **Azure Virtual Machine Scale Set (VMSS)**.

## 📁 Folder Structure

- `single-vm-deployment/` – Terraform project for deploying a **single VM** running MetaDefender Core or Storage Security.
- `vm-scale-set-deployment/` – Terraform project for deploying a **VMSS** with MetaDefender, ideal for production environments requiring auto‑scaling and high availability.
- `azure-terraform-modules/` – Terraform modules for deploying a all the resources needed for MetaDefender.
- `function_project/` – Azure Function code examples to handle the licensing automation for the MetaDefender products
- `README.md` – This file.

## ⚙️ Prerequisites

- Azure subscription with permission to create VMs, networking, VMSS, resource groups.
- [Terraform](https://www.terraform.io/) v1.x installed.
- [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli) configured locally.

## 🚀 Deployment Scenarios

### 1. Single VM
Best suited for development, testing, or simple production use.  
Uses MetaDefender Core image from [Azure Marketplace]()

### 2. VMSS (Virtual Machine Scale Set)
Recommended for enterprise production setups needing:
- Auto-scaling
- Redundancy and high availability
- Consistency via a shared VM image
Guided by the "VM Scale Set – MetaDefender Core" deployment [instructions](https://www.opswat.com/docs/mdcore/cloud-deployment/vm-scale-set-deployment?utm_source=chatgpt.com)

### MetaDefender Storage Security managed services
Both deployments can run MetaDefender Storage Security with Azure managed services instead of the PostgreSQL, Redis and RabbitMQ on the VM:

| Variable | Service |
| --- | --- |
| `DEPLOY_MDSS_POSTGRES` | Azure Database for PostgreSQL flexible server 17 in a delegated subnet, with the `MDSS` database |
| `DEPLOY_MDSS_REDIS` | Azure Managed Redis behind a private endpoint, TLS only (port 10000) |
| `DEPLOY_MDSS_RABBITMQ` | RabbitMQ on CloudAMQP (AMQPS). Azure has no managed AMQP 0-9-1 broker. Needs `CLOUDAMQP_API_KEY`. The broker is in `MD_REGION` unless `MDSS_CLOUDAMQP_REGION` names another, as `<cloud>::<region>` |

On first boot the VM adds the connection details to `/etc/mdss/customer.env`, with `DISABLED_SERVICES` listing the services it no longer runs, then starts MDSS. The details travel in the VM custom data, which cloud-init runs, so restrict who can read the VM configuration.

### MDSS group scaling and first-time setup

Every MDSS instance in the scale set runs all MDSS services, and they share the PostgreSQL, Redis and RabbitMQ above, so set all three variables to `true`.

- **First-time setup.** Set `MDSS_ACTIVATION_KEY` and `MDSS_ADMIN_EMAIL`. The first instance waits for MDSS, registers the administrator (`MDSS_ADMIN_USER`, with a generated password in the `MDSS_ADMIN_PASSWORD` output), accepts the EULA, activates the license online and finishes onboarding through the MDSS API (`mdss-onboarding.sh`, log in `/var/log/mdss-onboarding.log`). Later instances find the setup in the shared database and only start MDSS. MetaDefender Core is not needed for this; add it later in the web interface. Leave the key empty to set MDSS up in the web interface instead.
- **One license for the scale set.** The license is stored in the shared database, so one activation covers every instance. Never deactivate it when an instance is removed: that unlicenses all of them.
- **Size.** The scale set keeps a fixed number of instances. Start with `NUMBER_INSTANCES_MDSS = 1`, which runs the first-time setup; Terraform ignores later changes to the instance count, so resize it with `az vmss scale`. There is no scaling policy: the MDSS services already adjust their own concurrency to the CPU and memory they have, so CPU use stays high whenever there is work and says nothing about whether another instance would help. Add instances when the services report CPU or memory as their limit (`/api/healthz`, administrators only); when MetaDefender Core is the limit, more MDSS instances do not scan faster.
- **Health checks.** The load balancer checks `MDSS_LB_HEALTH_PATH` every 10 seconds: `/api/readyz` from MDSS 4.7.0, `/api/health` on older images. An instance leaves rotation after 3 failed checks (30 seconds).
- **Replacement.** Automatic instance repairs replace an instance only when the Application Health extension finds `/api/health` failing 3 times in a row, 30 seconds apart, and not during the first 30 minutes of a new instance. The load balancer's check plays no part in this, so an outage of a shared service takes instances out of rotation but never replaces every instance at once.
- **Spot.** Off by default. With `MDSS_SPOT_ENABLED = true` the first `MDSS_ON_DEMAND_BASE` instances keep regular priority and every instance above them is a Spot VM, deleted when Azure evicts it. Every instance runs all MDSS services, so keep at least one instance off Spot. When a Spot instance is reclaimed, the scans waiting or in progress on it are picked up by the remaining instances, and a remediation in progress on it can be reported as Failed.
- **Sessions.** The load balancer keeps each client on one instance (client IP affinity), which the MDSS web interface needs.
- **Upgrades.** Never run two MDSS versions against the same database: scale to 0, change the image, then scale back up so one instance runs the migrations first.

## 📘 Usage Guide

### 🟦 Single VM

```bash
cd single-vm-deployment/
# Update terraform.tfvars: VM_PWD, LICENSE_KEY_CORE, LICENSE_KEY_ICAP and the flags for each product to deploy
terraform init
terraform plan
terraform apply
```

Once deployed, retrieve the public IP and access the MetaDefender Core web portal.

### 🔁 VMSS (Virtual Machine Scale Set)

```bash
cd vmss/
# Update terraform.tfvars: VM_PWD, LICENSE_KEY_CORE, APIKEY and the flags for each product to deploy
terraform init
terraform plan
terraform apply
```

### 🔄 Updating Deployments
- Single VM: change VM size or image version, then reapply.
- VMSS: update image reference or auto-scaling settings, then run terraform apply.

### 🔐 Licensing
- Requires proper MetaDefender licenses.
- For VMSS setups, license activation can be integrated
    - (Only POC) Using API keys and startup scripts in the VM image of the Marketplace
    - (Production) Using Azure function trigger based on VM event. See code under `function_project/event_licensing_handler

### 🤝 Contributing
Contributions are welcome:

- Fork the repo.
- Create a branch: feature/azure-vmss-enhancement.
- Implement changes, test locally.
- Commit, push, and open a pull request.
- Use “enhancement” as a label.

### 📄 References
- VM Scale Set – MetaDefender Core deployment guide [instructions](https://www.opswat.com/docs/mdcore/cloud-deployment/vm-scale-set-deployment?utm_source=chatgpt.com)
- Single Azure VM – MetaDefender Core guide [instructions](https://www.opswat.com/docs/mdcore/cloud-deployment/single-azure-vm?utm_source=chatgpt.com)
