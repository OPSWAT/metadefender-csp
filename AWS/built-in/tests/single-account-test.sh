#!/usr/bin/env bash
# End-to-end test of the package in ONE account, without AWS Organizations:
#
#   1. publish the package to a bucket in this region
#   2. hub IAM stack; optionally attach its instance profile to an existing MDSS instance
#   3. self-managed StackSet roles
#   4. a test bucket tagged for MDSS
#   5. the spoke as a self-managed StackSet instance targeting this very account
#   6. upload a file and REQUIRE an accepted webhook for it and a discovered object in MDSS
#
# Everything it creates carries the mdss:managed tag and a fixed name prefix; tests/cleanup.sh
# removes it all. Exit status is non-zero on any failed step. Required environment:
#
#   MDSS_URL        https://<hub> as reachable from Lambda (public IP or DNS)
#   MDSS_API_KEY    MDSS API key with storage, scan and webhook permissions
# Optional:
#   HUB_INSTANCE_ID attach the hub instance profile to this EC2 instance (restored by cleanup.sh)
#   MDSS_TLS_VERIFY false for a self-signed hub certificate (default true)
#   AWS_REGION      region (default from the CLI configuration)
#   PREFIX          resource name prefix (default mdss-bi-test)
#   WAIT_SECONDS    how long to wait for the webhook and the discovery (default 180)
set -euo pipefail
cd "$(dirname "$0")/.."
: "${MDSS_URL:?}" "${MDSS_API_KEY:?}"
PREFIX="${PREFIX:-mdss-bi-test}"
REGION="${AWS_REGION:-$(aws configure get region)}"
ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
PKG_BUCKET="${PREFIX}-pkg-${ACCOUNT}-${REGION}"
DATA_BUCKET="${PREFIX}-data-${ACCOUNT}-${REGION}"
STATE="tests/.state-${ACCOUNT}-${REGION}.env"
WAIT_SECONDS="${WAIT_SECONDS:-180}"
tag='Key=mdss:managed,Value=true'
echo "account=$ACCOUNT region=$REGION prefix=$PREFIX"

say() { printf '\n== %s\n' "$*"; }
curl_opts=(-s --max-time 20 -H "ApiKey: $MDSS_API_KEY"); [ "${MDSS_TLS_VERIFY:-true}" = false ] && curl_opts+=(-k)

say "1. package bucket + publish"
if ! aws s3api head-bucket --bucket "$PKG_BUCKET" 2>/dev/null; then
  if [ "$REGION" = us-east-1 ]; then aws s3api create-bucket --bucket "$PKG_BUCKET" --region "$REGION" >/dev/null
  else aws s3api create-bucket --bucket "$PKG_BUCKET" --region "$REGION" --create-bucket-configuration LocationConstraint="$REGION" >/dev/null; fi
  aws s3api put-bucket-tagging --bucket "$PKG_BUCKET" --tagging "TagSet=[{$tag}]"
fi
tests/publish.sh "$PKG_BUCKET" > "$STATE.publish"
cat "$STATE.publish"
SPOKE_URL="$(grep SpokeTemplateUrl "$STATE.publish" | cut -d= -f2-)"
CODE_KEY="$(grep RegistrarCodeKey "$STATE.publish" | cut -d= -f2-)"

say "2. hub IAM stack"
aws cloudformation deploy --region "$REGION" --stack-name "${PREFIX}-hub-iam" --template-file hub/mdss-hub-iam.yaml \
  --capabilities CAPABILITY_NAMED_IAM --parameter-overrides HubRoleName="${PREFIX}-hub-instance" SpokeRoleName="${PREFIX}-spoke-access" \
  --tags mdss:managed=true --no-fail-on-empty-changeset
HUB_ROLE_ARN="$(aws cloudformation describe-stacks --region "$REGION" --stack-name "${PREFIX}-hub-iam" --query "Stacks[0].Outputs[?OutputKey=='HubRoleArn'].OutputValue" --output text)"
PROFILE_NAME="$(aws cloudformation describe-stacks --region "$REGION" --stack-name "${PREFIX}-hub-iam" --query "Stacks[0].Outputs[?OutputKey=='HubInstanceProfileName'].OutputValue" --output text)"
echo "HubRoleArn=$HUB_ROLE_ARN"
if [ -n "${HUB_INSTANCE_ID:-}" ]; then
  prev="$(aws ec2 describe-iam-instance-profile-associations --region "$REGION" --filters Name=instance-id,Values="$HUB_INSTANCE_ID" --query 'IamInstanceProfileAssociations[?State==`associated`].IamInstanceProfile.Arn' --output text)"
  if [ -z "$prev" ]; then
    aws ec2 associate-iam-instance-profile --region "$REGION" --instance-id "$HUB_INSTANCE_ID" --iam-instance-profile Name="$PROFILE_NAME" >/dev/null
    echo "attached instance profile $PROFILE_NAME to $HUB_INSTANCE_ID (credentials appear inside the instance within a minute)"
    echo "attached_profile_instance=$HUB_INSTANCE_ID" >> "$STATE"
  else
    echo "instance already has a profile ($prev); not changing it. Make sure it can assume ${PREFIX}-spoke-access-${REGION}."
  fi
fi

say "3. self-managed StackSet roles"
aws cloudformation deploy --region "$REGION" --stack-name "${PREFIX}-stackset-roles" --template-file stackset/self-managed-roles.yaml \
  --capabilities CAPABILITY_NAMED_IAM --parameter-overrides PackageBucketName="$PKG_BUCKET" --tags mdss:managed=true --no-fail-on-empty-changeset

say "4. data bucket tagged mdss:scan=true"
if ! aws s3api head-bucket --bucket "$DATA_BUCKET" 2>/dev/null; then
  if [ "$REGION" = us-east-1 ]; then aws s3api create-bucket --bucket "$DATA_BUCKET" --region "$REGION" >/dev/null
  else aws s3api create-bucket --bucket "$DATA_BUCKET" --region "$REGION" --create-bucket-configuration LocationConstraint="$REGION" >/dev/null; fi
fi
aws s3api put-bucket-tagging --bucket "$DATA_BUCKET" --tagging "TagSet=[{$tag},{Key=mdss:scan,Value=true}]"

say "5. spoke StackSet (self-managed, this account only)"
SS="${PREFIX}-spoke"
params="ParameterKey=HubRoleArn,ParameterValue=$HUB_ROLE_ARN ParameterKey=MdssUrl,ParameterValue=$MDSS_URL ParameterKey=MdssApiKey,ParameterValue=$MDSS_API_KEY ParameterKey=MdssTlsVerify,ParameterValue=${MDSS_TLS_VERIFY:-true} ParameterKey=PackageBucketName,ParameterValue=$PKG_BUCKET ParameterKey=RegistrarCodeKey,ParameterValue=$CODE_KEY ParameterKey=SpokeRoleName,ParameterValue=${PREFIX}-spoke-access ParameterKey=StorageNamePrefix,ParameterValue=${PREFIX}-"
if ! aws cloudformation describe-stack-set --region "$REGION" --stack-set-name "$SS" >/dev/null 2>&1; then
  aws cloudformation create-stack-set --region "$REGION" --stack-set-name "$SS" --template-url "$SPOKE_URL" \
    --capabilities CAPABILITY_NAMED_IAM --permission-model SELF_MANAGED --parameters $params --tags "$tag" >/dev/null
  op="$(aws cloudformation create-stack-instances --region "$REGION" --stack-set-name "$SS" --accounts "$ACCOUNT" --regions "$REGION" --query OperationId --output text)"
else
  op="$(aws cloudformation update-stack-set --region "$REGION" --stack-set-name "$SS" --template-url "$SPOKE_URL" \
    --capabilities CAPABILITY_NAMED_IAM --parameters $params --query OperationId --output text)"
fi
echo "operation $op"
while :; do
  st="$(aws cloudformation describe-stack-set-operation --region "$REGION" --stack-set-name "$SS" --operation-id "$op" --query StackSetOperation.Status --output text)"
  echo "  $st"; case "$st" in SUCCEEDED) break;; FAILED|STOPPED) aws cloudformation list-stack-set-operation-results --region "$REGION" --stack-set-name "$SS" --operation-id "$op" --output table; exit 1;; esac; sleep 15
done
INST="$(aws cloudformation list-stack-instances --region "$REGION" --stack-set-name "$SS" --query 'Summaries[0].StackId' --output text)"
aws cloudformation describe-stacks --region "$REGION" --stack-name "$INST" --query 'Stacks[0].Outputs' --output table
REGISTRY="$(aws cloudformation describe-stacks --region "$REGION" --stack-name "$INST" --query "Stacks[0].Outputs[?OutputKey=='RegistryParameter'].OutputValue" --output text)"
STORAGE_ID="$(aws ssm get-parameter --region "$REGION" --name "$REGISTRY" --query Parameter.Value --output text | python3 -c "import json,sys; r=json.load(sys.stdin); print(r['buckets'].get('$DATA_BUCKET',{}).get('storageId',''))")"
[ -n "$STORAGE_ID" ] || { echo "FAIL: the registry has no storage for $DATA_BUCKET"; exit 1; }
echo "storage_ids=$STORAGE_ID" >> "$STATE"
echo "registry=$REGISTRY storageId=$STORAGE_ID"

say "6. upload a file, require the accepted webhook and the discovery in MDSS"
key="built-in-test/$(date +%Y%m%dT%H%M%S).txt"
printf 'MDSS AWS Built-in single-account test %s\n' "$(date -u)" | aws s3 cp - "s3://$DATA_BUCKET/$key"
echo "uploaded s3://$DATA_BUCKET/$key"
deadline=$(( $(date +%s) + WAIT_SECONDS ))
webhook_ok=0
while [ "$(date +%s)" -lt "$deadline" ]; do
  line="$(aws logs filter-log-events --region "$REGION" --log-group-name "/aws/lambda/mdss-spoke-forwarder-${REGION}" --start-time "$(( ($(date +%s) - 600) * 1000 ))" \
    --filter-pattern "\"$key\"" --query 'events[].message' --output text 2>/dev/null | grep -F "\"status\": 200" | grep -F correlationId | head -1 || true)"
  if [ -n "$line" ]; then echo "$line"; webhook_ok=1; break; fi
  sleep 10
done
[ "$webhook_ok" = 1 ] || { echo "FAIL: no accepted webhook (HTTP 200 with correlationId) for $key within ${WAIT_SECONDS}s"; exit 1; }
discovered=0
while [ "$(date +%s)" -lt "$deadline" ]; do
  total="$(curl --fail "${curl_opts[@]}" "$MDSS_URL/api/scan/realtime/$STORAGE_ID" | python3 -c "import json,sys; s=json.load(sys.stdin).get('scan') or {}; print(int((s.get('scanStatusDto') or {}).get('totalFilesCount') or 0) if s.get('isRealTimeEnabled') else -1)")"
  if [ "$total" -ge 1 ]; then discovered=1; break; fi
  [ "$total" -lt 0 ] && { echo "FAIL: real-time scan is not enabled on $STORAGE_ID"; exit 1; }
  sleep 10
done
[ "$discovered" = 1 ] || { echo "FAIL: MDSS did not discover the object within ${WAIT_SECONDS}s"; exit 1; }
echo "MDSS real-time scan on $STORAGE_ID reports $total file(s) discovered"
echo; echo "PASS. Run tests/cleanup.sh to remove everything."
