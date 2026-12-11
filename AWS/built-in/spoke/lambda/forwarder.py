"""MDSS spoke forwarder. Reference copy of the code inlined in spoke/mdss-spoke.yaml
(the template is authoritative; tests/lint.sh checks both stay identical).

Turns an EventBridge "Object Created" event (or a classic S3 notification) into the record shape
the MDSS webhook expects and posts it to POST {MDSS_URL}/api/webhook/realtime. The bucket to
storageClientId map comes from the registry the registrar keeps in SSM; buckets that are not in
it are ignored, so one EventBridge rule can cover the whole account. The API key and the registry
are cached for a few minutes and refreshed on 401/403 or a bucket miss.
"""
import json, os, ssl, time, urllib.request, urllib.parse, urllib.error
import boto3

TTL = 300
CACHE = {"key": None, "key_at": 0.0, "map": {}, "map_at": 0.0}
CTX = ssl.create_default_context()
if os.environ.get("TLS_VERIFY", "true").lower() != "true":
    CTX.check_hostname = False
    CTX.verify_mode = ssl.CERT_NONE


def api_key(force=False):
    if force or CACHE["key"] is None or time.time() - CACHE["key_at"] > TTL:
        v = boto3.client("secretsmanager").get_secret_value(SecretId=os.environ["SECRET_ARN"])["SecretString"]
        try:
            CACHE["key"] = json.loads(v).get("apiKey", v)
        except ValueError:
            CACHE["key"] = v
        CACHE["key_at"] = time.time()
    return CACHE["key"]


def storage_map(force=False):
    if force or time.time() - CACHE["map_at"] > TTL:
        try:
            reg = json.loads(boto3.client("ssm").get_parameter(Name=os.environ["REGISTRY_PARAM"])["Parameter"]["Value"])
            CACHE["map"] = {b: e.get("storageClientId") for b, e in reg.get("buckets", {}).items()}
        except Exception as exc:  # noqa: BLE001 - keep the last map when the registry is briefly unavailable
            print(json.dumps({"warning": f"registry read failed: {exc}"}))
        CACHE["map_at"] = time.time()
    return CACHE["map"]


def records(event):
    if "Records" in event:  # classic S3 notification
        for r in event["Records"]:
            r["s3"]["object"]["key"] = urllib.parse.unquote_plus(r["s3"]["object"]["key"])
            yield r["s3"]["bucket"]["name"], r
        return
    d = event.get("detail", {})
    if event.get("source") != "aws.s3" or "bucket" not in d:
        return
    b, o = d["bucket"]["name"], d.get("object", {})
    yield b, {"eventVersion": "2.1", "eventSource": "aws:s3", "awsRegion": event.get("region"),
              "eventTime": event.get("time"), "eventName": "ObjectCreated:" + d.get("reason", "Put").replace(" ", ""),
              "s3": {"s3SchemaVersion": "1.0", "bucket": {"name": b, "arn": "arn:aws:s3:::" + b},
                     "object": {"key": o.get("key"), "size": o.get("size"), "eTag": o.get("etag"),
                                "versionId": o.get("version-id"), "sequencer": o.get("sequencer")}}}


def post(cid, rec, key):
    body = json.dumps({"storageClientId": cid, "metadata": json.dumps(rec)}).encode()
    req = urllib.request.Request(os.environ["MDSS_URL"].rstrip("/") + "/api/webhook/realtime", data=body, method="POST")
    req.add_header("ApiKey", key)
    req.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(req, context=CTX, timeout=30) as resp:
        return resp.status, resp.read().decode("utf-8", "replace")[:300]


def handler(event, context):
    sent = 0
    for bucket, rec in records(event):
        cid = storage_map().get(bucket) or storage_map(force=True).get(bucket)
        if not cid:
            continue
        try:
            status, body = post(cid, rec, api_key())
        except urllib.error.HTTPError as e:
            if e.code not in (401, 403):
                raise
            status, body = post(cid, rec, api_key(force=True))  # key rotated: refresh once and retry
        print(json.dumps({"bucket": bucket, "key": rec["s3"]["object"]["key"], "status": status, "response": body}))
        sent += 1
    return {"forwarded": sent}
