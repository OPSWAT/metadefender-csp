# MetaDefender Storage Security on AWS: Built-in package

CloudFormation package for the [AWS Built-in Competency](https://aws.amazon.com/partners/built-in-partner-solutions/)
(Customer-Deployed track). It deploys MDSS as a **hub** in one account and
onboards the S3 buckets of any number of **spoke** accounts automatically, through AWS
Organizations StackSets, with least-privilege IAM, IMDSv2, Secrets Manager for the API key and
EventBridge for event-based real-time protection. No MDSS code change is involved; the spoke
talks to the hub through the public MDSS REST API.

```
 management / delegated-admin account          member account (one per OU account and region)
 ┌───────────────────────────────┐             ┌─────────────────────────────────────────────┐
 │ mdss-spoke-stackset.yaml      │──deploys──▶ │ mdss-spoke.yaml                             │
 └───────────────────────────────┘             │  SpokeRole  ◀──sts:AssumeRole── hub MDSS    │
                                               │  ApiKeySecret (Secrets Manager)             │
 security / tooling account                    │  Registrar  ──POST /api/storage──▶ hub MDSS │
 ┌───────────────────────────────┐             │  EventBridge "Object Created" ──▶ Forwarder │
 │ mdss-hub.yaml (EC2 from the   │ ◀──────────────────────── POST /api/webhook/realtime ──┘ │
 │ BYOL Marketplace AMI)         │             │  S3 buckets tagged mdss:scan=true           │
 │ or mdss-hub-iam.yaml for an   │             └─────────────────────────────────────────────┘
 │ existing MDSS instance        │
 └───────────────────────────────┘
```

## Files

| Path | Purpose |
| --- | --- |
| `hub/mdss-hub.yaml` | MDSS instance from the *MetaDefender Storage Security (BYOL AMI)* listing (product code `3mup1qubt6hwmup405eljau0k`) in an existing VPC: instance role, IMDSv2 required, encrypted gp3 root volume, HTTPS only from `WebAccessCidr`, SSH optional and never world-open. |
| `hub/mdss-hub-iam.yaml` | Only the hub role and instance profile, for an MDSS instance that already exists (attach with `aws ec2 associate-iam-instance-profile`). |
| `spoke/mdss-spoke.yaml` | Per-account-and-region resources: `SpokeRole` (`<SpokeRoleName>-<region>`, IAM role names are account-global) trusted by the hub role, the API key in Secrets Manager, the registrar custom resource and its SSM registry, the EventBridge rule, the forwarder Lambda, managed log groups and a dead-letter queue. |
| `spoke/lambda/registrar.py` | Custom resource code (`registrar-<hash>.zip`, published to a package bucket in each region). Selects buckets, enables EventBridge on them, scopes `SpokeRole` to exactly those buckets, creates the MDSS account and storage units, starts the event-based real-time scan and records what it owns in `/mdss/spoke/<stack>/registry` (SSM). Update reconciles that registry against the new selection, role and workflow; Delete removes exactly the registry's entries and never blocks stack deletion. |
| `spoke/lambda/forwarder.py` | Reference copy of the forwarder inlined in the spoke template. |
| `stackset/mdss-spoke-stackset.yaml` | Service-managed StackSet with automatic deployment to organizational units. |
| `stackset/self-managed-roles.yaml` | The two StackSet roles for a single-account test without Organizations. |
| `tests/lint.sh` | cfn-lint, cfn-guard (`tests/rules.guard`), Python compile, inline/reference consistency. |
| `tests/publish.sh` | Uploads templates and `registrar.zip` to a package bucket and prints the URLs. |
| `tests/single-account-test.sh`, `tests/cleanup.sh` | End-to-end test in one account and its teardown. |
| `.taskcat.yml` | taskcat configuration for the AWS review. |

## Deployment

1. **Package.** Lambda code must live in the function's region, so create one bucket per target
   region named `<prefix><region>` (readable by every target account, for example through a
   bucket policy for the organization) and run `tests/publish.sh <bucket>` for each. It prints
   `SpokeTemplateUrl` and `RegistrarCodeKey`; the key is content-hashed and identical in every
   bucket, and a new registrar build is a new key, which is what makes a stack update redeploy
   the Lambda and re-run the registration. Pass `PackageBucketPrefix` (multi-region) or
   `PackageBucketName` (single region).
2. **Hub.** Deploy `hub/mdss-hub.yaml` in the security or tooling account
   (`tests/params/hub.example.json`), subscribe the account to the BYOL listing first. Finish the
   MDSS onboarding in the console (admin user, license key, MetaDefender Core instance, workflows),
   then create an API key under *Settings > API keys* with storage, scan and webhook permissions.
   For an existing MDSS instance deploy `hub/mdss-hub-iam.yaml` instead and attach the profile.
   Set `HttpPutResponseHopLimit` to 2 on existing instances so the SDK inside the containers
   reaches IMDSv2.
3. **Tag the buckets** to protect with `mdss:scan=true`, or pass explicit `BucketNames` per stack.
4. **Spokes.** From the management account or a delegated StackSet administrator deploy
   `stackset/mdss-spoke-stackset.yaml` (`tests/params/stackset.example.json`). Every account in the
   selected OUs, now and later, receives the spoke in each selected region. For a single account
   deploy `spoke/mdss-spoke.yaml` directly (`tests/params/spoke.example.json`).
5. **Verify.** The spoke stack outputs the registered buckets and MDSS storage IDs. Uploading an
   object to a registered bucket shows up in the hub as a real-time scan within seconds.

Removing an account from the OU, or deleting the stack, deletes the spoke resources and the
storage units and account the registry lists in the hub. EventBridge notifications stay enabled on
the buckets. Changing `SpokeRoleName` or `MdssWorkflowId` is reconciled in place (new account and
storage units, or restarted scans). Changing `MdssUrl` re-registers against the new hub but does
not clean the old hub: delete the stack first when moving hubs. If the hub is unreachable during
deletion the stack still deletes and the registrar reports what it left in MDSS.

## IAM policies and why

| Principal | Allowed | Reason |
| --- | --- | --- |
| Hub instance role | `sts:AssumeRole` on `arn:aws:iam::*:role/<SpokeRoleName>` only; `secretsmanager:GetSecretValue` on `mdss/*` secrets of its own account; KMS decrypt only through Secrets Manager; the AWS managed `AmazonSSMManagedInstanceCore` and `CloudWatchAgentServerPolicy` | The hub never holds bucket permissions itself. Everything it does in a member account goes through that account's spoke role, which the member account owns and can revoke. |
| Spoke role | `s3:ListAllMyBuckets`, `s3:GetBucketLocation`; list, get, put, delete and tag objects **only on the buckets the registrar selected** (inline policy `mdss-selected-buckets`); KMS only via S3 | Put and delete are needed for remediation (quarantine, sanitised copy, delete). Read-only scanning works with the Get and List actions alone; remove the Put and Delete actions in the registrar if remediation is not wanted. |
| Spoke Lambda role | `AWSLambdaBasicExecutionRole`; read the API-key secret; read, write and delete the stack's own SSM registry parameter; list buckets and their tags and location; get and put bucket notification configuration; `iam:PutRolePolicy` on the spoke role only; send to the dead-letter queue | The registrar needs the notification permission to enable EventBridge on a bucket, the IAM permission to scope the spoke role to the selected buckets, and the registry to know what it owns. |
| StackSet execution role (test only) | CloudFormation, IAM on `mdss-*` roles, Lambda, EventBridge, SQS, Logs, Secrets Manager, S3 notification and tagging | Replaces AdministratorAccess for the single-account test; Organizations-managed StackSets do not need it. |

No static access keys exist anywhere in the package. The MDSS API key is the one
secret, and it lives in Secrets Manager and is read at runtime by the Lambdas.

## Logging

| Log | Where |
| --- | --- |
| Registrar and forwarder | CloudWatch Logs, `/aws/lambda/mdss-spoke-registrar-<region>` and `/aws/lambda/mdss-spoke-forwarder-<region>`; each forwarded event is one JSON line with bucket, key and the MDSS response |
| Undeliverable events | SQS `mdss-spoke-forwarder-dlq-<region>`, 14 days retention, encrypted |
| MDSS application and audit logs | On the hub instance (`/var/log/mdss`, audit log in the MDSS console and REST API); with the CloudWatch agent on the hub they can be shipped to CloudWatch Logs |
| API and control-plane activity | CloudTrail in every account (not created by this package) |

## Testing without an AWS Organization

```
export MDSS_URL=https://<hub> MDSS_API_KEY=<key> HUB_INSTANCE_ID=i-...   # instance id optional
tests/lint.sh
tests/single-account-test.sh      # publishes, deploys hub IAM, roles, data bucket, spoke StackSet, uploads a file
tests/cleanup.sh                  # removes everything, restores the instance profile
```

The single-account test exercises every resource and the registrar and forwarder end to end.
What it cannot prove is the service-managed StackSet rollout to organizational units with
automatic deployment, which needs an Organization; that run uses
`stackset/mdss-spoke-stackset.yaml` unchanged.

## Limits and notes

- One spoke stack per account and region; the registrar only registers buckets located in the
  stack's region. Deploy the StackSet in every region that holds buckets.
- The MDSS group and workflow default to the first group and the default workflow; pass
  `MdssGroupId` and `MdssWorkflowId` to choose.
- The forwarder receives every `Object Created` event in the account and region and drops buckets
  that are not registered. On very busy accounts, narrow the EventBridge rule to the registered
  buckets.
- The hub must be reachable from the spoke Lambdas on 443: a public DNS name, a VPC-peered or
  Transit Gateway path with the Lambdas inside the VPC (`LambdaSubnetIds`), or PrivateLink.
  Subnet and security group IDs are account-specific, so a StackSet that sets them must target
  accounts sharing them; otherwise use one StackSet per account or a public hub endpoint.
- One spoke stack holds at most about 60 buckets (its registry lives in an 8 KiB SSM parameter);
  the registrar refuses larger selections before changing anything. Split by tag or bucket list.
- `SshAccessCidr` rejects `0.0.0.0/0`; `CoreAccessCidr`/`CorePort` add egress to a separate
  MetaDefender Core when it is not on 443.
- `MdssTlsVerify=false` is for labs with a self-signed certificate only.
