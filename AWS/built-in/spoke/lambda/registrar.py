"""MDSS spoke registrar: CloudFormation custom resource (Custom::MdssStorage).

For every bucket of this account and region selected by the stack (explicit list or a tag), it
enables EventBridge notifications on the bucket, scopes the spoke role to exactly those buckets,
registers the bucket in the hub MDSS as an Amazon S3 storage unit under an MDSS account that
carries the spoke-role credentials, and starts an event-based real-time scan on it.

What this registration owns is written to an SSM parameter (the registry). Update reconciles the
registry against the new selection (removed buckets are deregistered, new ones registered, a
changed role or workflow is applied) and Delete removes exactly the registry's entries, never
anything else in the hub. The forwarder reads the same registry.

Only the MDSS REST API is used, so no MDSS code change is needed. Packaged by tests/publish.sh.
"""

import hashlib
import json
import logging
import os
import re
import ssl
import time
import urllib.error
import urllib.parse
import urllib.request

import boto3

log = logging.getLogger()
log.setLevel(logging.INFO)

S3_VENDOR_TYPE = 0      # StorageVendorType.AmazonS3
AWS_SDK_PROTOCOL = 3    # StorageProtocolType.AwsSdk
EVENT_BASED = 1         # RealTimeHandlingTypeDto.EventBased
RTP_NAME = "Real Time Process"
NAME_MAX = 60
# IAM changes (new role, trust, inline policy) take seconds to propagate; the hub's STS AssumeRole
# and S3 test fail until then. Wait once after writing the policy, then retry the storage test.
IAM_SETTLE_SECONDS = 12
TEST_RETRIES = 6
TEST_RETRY_SECONDS = 15
# SSM advanced-tier parameters hold 8 KiB; stay under it with margin and fail before changing anything.
REGISTRY_MAX_BYTES = 7600
REGISTRY_VERSION = 1


# ----------------------------------------------------------------------------- MDSS REST client
class Mdss:
    def __init__(self, base_url, api_key, tls_verify=True):
        self.base = base_url.rstrip("/")
        self.key = api_key
        self.ctx = ssl.create_default_context()
        if not tls_verify:
            self.ctx.check_hostname = False
            self.ctx.verify_mode = ssl.CERT_NONE

    def _call(self, method, path, body=None, content_type=None):
        req = urllib.request.Request(self.base + path, data=body, method=method)
        req.add_header("ApiKey", self.key)
        req.add_header("Accept", "application/json")
        if content_type:
            req.add_header("Content-Type", content_type)
        try:
            with urllib.request.urlopen(req, context=self.ctx, timeout=60) as resp:
                raw = resp.read().decode("utf-8", "replace")
                return resp.status, (json.loads(raw) if raw.strip() else {})
        except urllib.error.HTTPError as e:
            raw = e.read().decode("utf-8", "replace")
            log.error("MDSS %s %s -> %s %s", method, path, e.code, raw[:500])
            try:
                return e.code, json.loads(raw)
            except ValueError:
                return e.code, {"raw": raw}

    def get(self, path):
        return self._call("GET", path)

    def post_json(self, path, obj):
        return self._call("POST", path, json.dumps(obj).encode(), "application/json")

    def post_form(self, path, fields):
        boundary = "----mdss" + hashlib.sha1(os.urandom(16)).hexdigest()[:16]
        parts = [f"--{boundary}\r\nContent-Disposition: form-data; name=\"{k}\"\r\n\r\n{v}\r\n" for k, v in fields.items()]
        body = ("".join(parts) + f"--{boundary}--\r\n").encode()
        return self._call("POST", path, body, f"multipart/form-data; boundary={boundary}")

    def delete(self, path):
        return self._call("DELETE", path)


def find_key(obj, *names):
    """Case-insensitive search for the first of `names` anywhere in a JSON object."""
    wanted = [n.lower() for n in names]
    stack = [obj]
    while stack:
        cur = stack.pop(0)
        if isinstance(cur, dict):
            for k, v in cur.items():
                if k.lower() in wanted and isinstance(v, (str, int)):
                    return v
            stack.extend(cur.values())
        elif isinstance(cur, list):
            stack.extend(cur)
    return None


def find_items(obj):
    """First list of dicts that carry an 'id' field, wherever the API nests it."""
    stack = [obj]
    while stack:
        cur = stack.pop(0)
        if isinstance(cur, list) and cur and isinstance(cur[0], dict) and any(k.lower() == "id" for k in cur[0]):
            return cur
        if isinstance(cur, dict):
            stack.extend(cur.values())
        elif isinstance(cur, list):
            stack.extend(cur)
    return []


def item_id(item):
    return next(v for k, v in item.items() if k.lower() == "id")


def short_hash(text, n=8):
    return hashlib.sha256(text.encode()).hexdigest()[:n]


# ----------------------------------------------------------------------------- naming
def storage_name(prefix, bucket):
    """MDSS name for a bucket. Names over 60 characters are shortened with a hash so that two long
    bucket names sharing a prefix never map to the same storage unit."""
    name = re.sub(r"[^A-Za-z0-9._ -]", "-", f"{prefix}{bucket}")
    if len(name) <= NAME_MAX:
        return name
    suffix = "-" + short_hash(f"{prefix}{bucket}")
    return name[:NAME_MAX - len(suffix)] + suffix


def account_name(props, region):
    """One MDSS account per stack and role: the role ARN is part of the name, so a role change creates
    a new account and the storage units are re-created under it."""
    return storage_name(props.get("StorageNamePrefix", "aws-"),
                        f"{props.get('AwsAccountId', 'account')}-{region}-{short_hash(props['SpokeRoleArn'], 6)}")


# ----------------------------------------------------------------------------- AWS side
def tagged_buckets(tag_key, tag_val):
    """Bucket names carrying the tag: one Resource Groups Tagging API call, with the per-bucket
    S3 loop as fallback when that API is not permitted."""
    try:
        api = boto3.client("resourcegroupstaggingapi")
        names, token = [], ""
        while True:
            page = api.get_resources(ResourceTypeFilters=["s3:bucket"], TagFilters=[{"Key": tag_key, "Values": [tag_val]}],
                                     PaginationToken=token)
            names += [r["ResourceARN"].split(":::", 1)[1] for r in page.get("ResourceTagMappingList", [])]
            token = page.get("PaginationToken") or ""
            if not token:
                return names
    except Exception as exc:  # noqa: BLE001 - permission or region quirks fall back to S3
        log.warning("tagging API unavailable (%s), scanning buckets one by one", exc)
    s3 = boto3.client("s3")
    names = []
    for b in s3.list_buckets().get("Buckets", []):
        try:
            tags = {t["Key"]: t["Value"] for t in s3.get_bucket_tagging(Bucket=b["Name"])["TagSet"]}
        except s3.exceptions.ClientError:
            continue
        if tags.get(tag_key) == tag_val:
            names.append(b["Name"])
    return names


def select_buckets(props, region):
    s3 = boto3.client("s3")
    explicit = [b.strip() for b in props.get("BucketNames", []) if b and b.strip()]
    candidates = explicit or tagged_buckets(props.get("BucketTagKey", "mdss:scan"), props.get("BucketTagValue", "true"))
    selected = []
    for b in candidates:
        try:
            loc = s3.get_bucket_location(Bucket=b).get("LocationConstraint") or "us-east-1"
        except s3.exceptions.ClientError as exc:
            log.warning("skip %s: %s", b, exc)
            continue
        if loc == "EU":
            loc = "eu-west-1"
        if loc == region:
            selected.append(b)
        else:
            log.info("skip %s: bucket region %s, stack region %s", b, loc, region)
    return sorted(set(selected))


def scope_spoke_role(role_name, buckets):
    """Inline policy on the spoke role with the exact ARNs of the selected buckets (least privilege)."""
    iam = boto3.client("iam")
    if not buckets:
        try:
            iam.delete_role_policy(RoleName=role_name, PolicyName="mdss-selected-buckets")
        except iam.exceptions.NoSuchEntityException:
            pass
        return
    arns = [f"arn:aws:s3:::{b}" for b in buckets]
    doc = {"Version": "2012-10-17", "Statement": [
        {"Sid": "Buckets", "Effect": "Allow", "Resource": arns,
         "Action": ["s3:ListBucket", "s3:GetBucketVersioning", "s3:GetBucketTagging", "s3:GetBucketLocation"]},
        {"Sid": "Objects", "Effect": "Allow", "Resource": [a + "/*" for a in arns],
         "Action": ["s3:GetObject", "s3:GetObjectVersion", "s3:GetObjectTagging", "s3:PutObjectTagging",
                    "s3:PutObject", "s3:DeleteObject", "s3:DeleteObjectVersion"]},
    ]}
    iam.put_role_policy(RoleName=role_name, PolicyName="mdss-selected-buckets", PolicyDocument=json.dumps(doc))
    log.info("spoke role %s scoped to %s", role_name, ", ".join(buckets))


def enable_eventbridge(bucket):
    s3 = boto3.client("s3")
    cfg = s3.get_bucket_notification_configuration(Bucket=bucket)
    cfg.pop("ResponseMetadata", None)
    if "EventBridgeConfiguration" in cfg:
        return
    cfg["EventBridgeConfiguration"] = {}
    s3.put_bucket_notification_configuration(Bucket=bucket, NotificationConfiguration=cfg)
    log.info("EventBridge notifications enabled on %s (existing configuration kept)", bucket)


def api_key(secret_arn):
    val = boto3.client("secretsmanager").get_secret_value(SecretId=secret_arn)["SecretString"]
    try:
        return json.loads(val).get("apiKey", val)
    except ValueError:
        return val


# ----------------------------------------------------------------------------- registry (SSM)
def registry_load(name):
    ssm = boto3.client("ssm")
    try:
        return json.loads(ssm.get_parameter(Name=name)["Parameter"]["Value"])
    except ssm.exceptions.ParameterNotFound:
        return None


def registry_save(name, reg):
    value = json.dumps(reg, separators=(",", ":"))
    if len(value.encode()) > REGISTRY_MAX_BYTES:
        raise RuntimeError(f"registry would be {len(value)} bytes, above the {REGISTRY_MAX_BYTES} limit; "
                           "split the buckets over several spoke stacks")
    boto3.client("ssm").put_parameter(Name=name, Value=value, Type="String", Tier="Intelligent-Tiering", Overwrite=True)


def registry_delete(name):
    ssm = boto3.client("ssm")
    try:
        ssm.delete_parameter(Name=name)
    except ssm.exceptions.ParameterNotFound:
        pass


def registry_estimate(buckets):
    """Size check before any change is made in the hub."""
    size = 120 + sum(len(b) + 130 for b in buckets)
    if size > REGISTRY_MAX_BYTES:
        raise RuntimeError(f"{len(buckets)} buckets need about {size} bytes of registry, above the "
                           f"{REGISTRY_MAX_BYTES} limit; split the buckets over several spoke stacks")


# ----------------------------------------------------------------------------- MDSS side
def credentials_json(role_arn, region):
    return json.dumps({
        "accessKeyId": "", "secretAccessKey": "", "regionEndpoint": region,
        "assumeRoleArn": role_arn, "useIamRole": True,
        "clientSideEncryption": {"enabled": False, "secretStore": {"name": "", "location": 0}},
        "useClientSideEncryption": False, "usePathStyleAddressing": False,
        "serviceUrl": {"s3ServiceUrl": "", "secretsManagerServiceUrl": "", "kmsServiceUrl": ""},
        "secretName": "",
    })


def group_id(mdss, wanted):
    if wanted:
        return wanted
    status, body = mdss.get("/api/group?startIndex=0&count=1")
    items = find_items(body)
    if status != 200 or not items:
        raise RuntimeError(f"no MDSS group found (HTTP {status})")
    return item_id(items[0])


def workflow_id(mdss, wanted):
    if wanted:
        return wanted
    status, body = mdss.get("/api/workflow")
    items = find_items(body)
    if status != 200 or not items:
        raise RuntimeError(f"no MDSS workflow found (HTTP {status})")
    default = [w for w in items if str(find_key(w, "isDefault")).lower() == "true"]
    return item_id((default or items)[0])


def find_account(mdss, name):
    start = 0
    while True:  # the API caps count at 100 per page
        status, body = mdss.get(f"/api/account?startIndex={start}&count=100")
        if status != 200:
            return None
        items = find_items(body)
        for a in items:
            if a.get("name") == name:
                return item_id(a)
        if len(items) < 100:
            return None
        start += 100


def ensure_account(mdss, props, region, gid):
    name = account_name(props, region)
    aid = find_account(mdss, name)
    if aid:
        log.info("MDSS account %s already exists as %s", name, aid)
        return aid
    status, body = mdss.post_form("/api/account", {
        "Name": name,
        "Description": f"AWS Built-in spoke {props.get('AwsAccountId', '')} {region} role {props['SpokeRoleArn']} (CloudFormation managed)",
        "Credentials": credentials_json(props["SpokeRoleArn"], region),
        "ProtocolType": AWS_SDK_PROTOCOL,
        "VendorType": S3_VENDOR_TYPE,
        "AutoDiscovery": "false",
        "GroupId": gid,
    })
    aid = find_key(body, "accountId", "id") if status < 300 else None
    if not aid:
        raise RuntimeError(f"POST /api/account failed: HTTP {status} {json.dumps(body)[:400]}")
    log.info("MDSS account %s created as %s", name, aid)
    return aid


def delete_account(mdss, aid):
    """MDSS refuses to delete an account that still owns storage units, which is the guard we want."""
    st, body = mdss.delete(f"/api/account/{aid}")
    log.info("MDSS account %s delete -> HTTP %s %s", aid, st, find_key(body, "responseKey") or "")


def storage_detail(mdss, sid):
    status, detail = mdss.get(f"/api/storage/{sid}")
    return detail if status == 200 else None


def start_rtp(mdss, sid, wid):
    scan = {"Name": RTP_NAME, "Priority": 1, "StorageIds": [sid], "WorkflowId": wid,
            "ScanConfigDto": {"RealTimeScanConfig": {"IsEnabled": True, "HandlingType": EVENT_BASED}}}
    status, body = mdss.post_json("/api/scan/start", scan)
    if status >= 300:
        scan["ScanConfigDto"]["RealTimeScanConfig"]["HandlingType"] = "EventBased"
        status, body = mdss.post_json("/api/scan/start", scan)
    if status >= 300:
        raise RuntimeError(f"real-time scan start on {sid} failed: HTTP {status} {json.dumps(body)[:400]}")
    return find_key(body, "scanId", "id")


def stop_scan(mdss, scan_id):
    st, _ = mdss.post_json(f"/api/scan/stop/{scan_id}", {})
    log.info("stopped scan %s (HTTP %s)", scan_id, st)


def delete_storage(mdss, sid):
    """DELETE /api/storage/{id}; MDSS answers 409 while a scan runs, so stop the scans it names first."""
    status = None
    for attempt in range(1, 5):
        status, body = mdss.delete(f"/api/storage/{sid}")
        if status < 300 or status == 404:
            return status
        running = [s.get("scanId") for s in (body.get("runningScans") or []) if s.get("scanId")]
        if status == 409 and running:
            for scan_id in running:
                stop_scan(mdss, scan_id)
            time.sleep(5 * attempt)
            continue
        return status
    return status


def register(mdss, props, bucket, region, gid, wid, aid):
    name = storage_name(props.get("StorageNamePrefix", "aws-"), bucket)
    form = {
        "Name": name,
        "StorageVendorType": S3_VENDOR_TYPE,
        "StorageProtocolType": AWS_SDK_PROTOCOL,
        "AccountId": aid,
        "Source": json.dumps({"bucketName": bucket, "folderLocation": ""}),
        "GroupId": gid,
        "TransferMetadataAndChecksum": "false",
    }
    for attempt in range(1, TEST_RETRIES + 1):
        status, body = mdss.post_form("/api/storage", form)
        if status < 300 and find_key(body, "storageId"):
            break
        key = find_key(body, "responseKey")
        if key == "REST_API_MSG_TEST_STORAGE_FAILED" and attempt < TEST_RETRIES:
            log.info("storage test for %s failed (attempt %d), waiting %ss for IAM to settle", bucket, attempt, TEST_RETRY_SECONDS)
            time.sleep(TEST_RETRY_SECONDS)
            continue
        if attempt == 1 and "NAME" in str(key).upper() and "EXIST" in str(key).upper():
            form["Name"] = storage_name(props.get("StorageNamePrefix", "aws-"), f"{bucket}-{short_hash(aid, 6)}")
            continue
        raise RuntimeError(f"POST /api/storage for {bucket} failed: HTTP {status} {json.dumps(body)[:400]}")
    sid = find_key(body, "storageId")
    detail = storage_detail(mdss, sid)
    scid = find_key(detail, "storageClientId") if detail else None
    if not scid:
        raise RuntimeError(f"storage {sid} created for {bucket} but storageClientId missing: {json.dumps(detail)[:300]}")
    return {"storageId": sid, "storageClientId": scid, "scanId": start_rtp(mdss, sid, wid)}


def still_valid(mdss, entry, aid):
    """A registry entry is reusable when the storage still exists, belongs to our account and has its client id."""
    detail = storage_detail(mdss, entry.get("storageId", ""))
    if not detail:
        return None
    if find_key(detail, "accountId") != aid:
        return None
    scid = find_key(detail, "storageClientId")
    return {**entry, "storageClientId": scid} if scid else None


# ----------------------------------------------------------------------------- CloudFormation glue
def respond(event, context, status, data=None, reason=None):
    physical_id = f"mdss-spoke-registration-{short_hash(event['StackId'] + event['LogicalResourceId'], 12)}"
    body = json.dumps({
        "Status": status, "Reason": reason or f"see CloudWatch log {context.log_stream_name}",
        "PhysicalResourceId": physical_id,   # stable across property changes: never a replacement
        "StackId": event["StackId"], "RequestId": event["RequestId"],
        "LogicalResourceId": event["LogicalResourceId"], "NoEcho": False, "Data": data or {},
    }).encode()
    req = urllib.request.Request(event["ResponseURL"], data=body, method="PUT")
    req.add_header("Content-Type", "")
    req.add_header("Content-Length", str(len(body)))
    urllib.request.urlopen(req, timeout=30).read()


def on_delete(event, props, region):
    # Our inline policy must go first, or CloudFormation cannot delete the spoke role.
    try:
        scope_spoke_role(props["SpokeRoleName"], [])
    except Exception as exc:  # noqa: BLE001
        log.warning("could not remove the inline policy from %s: %s", props.get("SpokeRoleName"), exc)
    reg = registry_load(props["RegistryParameter"]) or {"buckets": {}, "accountId": None}
    mdss = Mdss(props["MdssUrl"], api_key(props["SecretArn"]), str(props.get("TlsVerify", "true")).lower() == "true")
    removed = []
    for b, e in reg.get("buckets", {}).items():
        removed.append(f"{b}:{delete_storage(mdss, e['storageId'])}")
    if reg.get("accountId"):
        delete_account(mdss, reg["accountId"])
    registry_delete(props["RegistryParameter"])
    return {"Removed": ",".join(removed)[:1000]}


def on_create_or_update(event, props, region):
    mdss = Mdss(props["MdssUrl"], api_key(props["SecretArn"]), str(props.get("TlsVerify", "true")).lower() == "true")
    buckets = select_buckets(props, region)
    registry_estimate(buckets)
    reg = registry_load(props["RegistryParameter"]) or {}
    old = reg.get("buckets", {})
    gid = group_id(mdss, props.get("GroupId"))
    wid = workflow_id(mdss, props.get("WorkflowId"))
    scope_spoke_role(props["SpokeRoleName"], buckets)
    if buckets:
        time.sleep(IAM_SETTLE_SECONDS)
    aid = ensure_account(mdss, props, region, gid) if buckets else None
    role_changed = reg.get("roleArn") not in (None, props["SpokeRoleArn"])
    workflow_changed = reg.get("workflowId") not in (None, wid)
    new = {}
    for b in buckets:
        entry = None if role_changed else (still_valid(mdss, old[b], aid) if b in old else None)
        if entry is None and b in old:
            log.info("%s: previous registration %s is retired", b, old[b].get("storageId"))
            delete_storage(mdss, old[b]["storageId"])
        enable_eventbridge(b)
        if entry is None:
            entry = register(mdss, props, b, region, gid, wid, aid)
            log.info("%s registered as %s", b, entry["storageId"])
        elif workflow_changed:
            if entry.get("scanId"):
                stop_scan(mdss, entry["scanId"])
            entry["scanId"] = start_rtp(mdss, entry["storageId"], wid)
            log.info("%s: real-time scan restarted with workflow %s", b, wid)
        new[b] = entry
    for b, e in old.items():
        if b not in new:
            log.info("%s no longer selected: deregistering %s", b, e.get("storageId"))
            delete_storage(mdss, e["storageId"])
    if reg.get("accountId") and reg["accountId"] != aid:
        delete_account(mdss, reg["accountId"])
    reg = {"version": REGISTRY_VERSION, "region": region, "mdssUrl": props["MdssUrl"], "roleArn": props["SpokeRoleArn"],
           "accountId": aid, "workflowId": wid, "buckets": new}
    registry_save(props["RegistryParameter"], reg)
    names = ",".join(new)
    return {"RegistryParameter": props["RegistryParameter"], "Count": str(len(new)),
            "BucketNames": names if len(names) <= 1000 else names[:997] + "..."}


def handler(event, context):
    log.info("request %s for %s", event.get("RequestType"), event.get("LogicalResourceId"))
    props = event.get("ResourceProperties", {})
    region = os.environ.get("AWS_REGION", "us-east-1")
    try:
        if event["RequestType"] == "Delete":
            respond(event, context, "SUCCESS", on_delete(event, props, region))
        else:
            respond(event, context, "SUCCESS", on_create_or_update(event, props, region))
    except Exception as exc:  # noqa: BLE001 - every failure must reach CloudFormation
        log.exception("registrar failed")
        if event.get("RequestType") == "Delete":
            # Never leave a stack stuck in DELETE_FAILED because the hub is unreachable: report success and
            # say what was left behind; the storage units can be removed in the MDSS console.
            respond(event, context, "SUCCESS", {"Warning": f"MDSS cleanup skipped: {type(exc).__name__}: {exc}"[:900]})
            return
        respond(event, context, "FAILED", reason=f"{type(exc).__name__}: {exc}"[:900])
