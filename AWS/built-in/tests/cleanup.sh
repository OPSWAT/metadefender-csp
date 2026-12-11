#!/usr/bin/env bash
# Removes everything tests/single-account-test.sh created, in reverse order, and restores the
# hub instance profile association if the test attached one. Safe to re-run.
#
# The spoke StackSet goes first; if its instance or the StackSet cannot be deleted the script
# stops with a non-zero exit and leaves the buckets, roles and state in place, because the spoke
# stack still needs them to finish deleting (the registrar reads the package bucket and the
# execution role). Fix the reported operation, then run again.
set -uo pipefail
cd "$(dirname "$0")/.."
PREFIX="${PREFIX:-mdss-bi-test}"
REGION="${AWS_REGION:-$(aws configure get region)}"
ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
PKG_BUCKET="${PREFIX}-pkg-${ACCOUNT}-${REGION}"
DATA_BUCKET="${PREFIX}-data-${ACCOUNT}-${REGION}"
STATE="tests/.state-${ACCOUNT}-${REGION}.env"
SS="${PREFIX}-spoke"
say() { printf '\n== %s\n' "$*"; }

say "spoke StackSet instances (runs the registrar delete, removing the MDSS storage units)"
if aws cloudformation describe-stack-set --region "$REGION" --stack-set-name "$SS" >/dev/null 2>&1; then
  if [ "$(aws cloudformation list-stack-instances --region "$REGION" --stack-set-name "$SS" --query 'length(Summaries)' --output text)" != "0" ]; then
    op="$(aws cloudformation delete-stack-instances --region "$REGION" --stack-set-name "$SS" --accounts "$ACCOUNT" --regions "$REGION" --no-retain-stacks --query OperationId --output text)" || { echo "could not start the instance deletion"; exit 1; }
    while :; do
      st="$(aws cloudformation describe-stack-set-operation --region "$REGION" --stack-set-name "$SS" --operation-id "$op" --query StackSetOperation.Status --output text)"
      echo "  $st"
      case "$st" in
        SUCCEEDED) break ;;
        FAILED|STOPPED|"")
          aws cloudformation list-stack-set-operation-results --region "$REGION" --stack-set-name "$SS" --operation-id "$op" --query 'Summaries[].[Status,StatusReason]' --output text | cut -c1-300
          echo "stack instance deletion did not succeed; buckets, roles and state are kept so the stack can still be deleted. Fix and re-run."; exit 1 ;;
      esac
      sleep 15
    done
  fi
  aws cloudformation delete-stack-set --region "$REGION" --stack-set-name "$SS" || { echo "could not delete the StackSet; nothing else removed"; exit 1; }
  echo "stack set deleted"
fi

say "data and package buckets"
for b in "$DATA_BUCKET" "$PKG_BUCKET"; do
  if aws s3api head-bucket --bucket "$b" 2>/dev/null; then aws s3 rm "s3://$b" --recursive --only-show-errors; aws s3api delete-bucket --bucket "$b" --region "$REGION" && echo "deleted $b"; fi
done

say "StackSet roles"
aws cloudformation delete-stack --region "$REGION" --stack-name "${PREFIX}-stackset-roles" 2>/dev/null && aws cloudformation wait stack-delete-complete --region "$REGION" --stack-name "${PREFIX}-stackset-roles" && echo "roles stack deleted"

say "hub instance profile association"
if [ -f "$STATE" ] && grep -q '^attached_profile_instance=' "$STATE"; then
  iid="$(grep '^attached_profile_instance=' "$STATE" | tail -1 | cut -d= -f2)"
  assoc="$(aws ec2 describe-iam-instance-profile-associations --region "$REGION" --filters Name=instance-id,Values="$iid" --query 'IamInstanceProfileAssociations[?State==`associated`].AssociationId' --output text)"
  [ -n "$assoc" ] && aws ec2 disassociate-iam-instance-profile --region "$REGION" --association-id "$assoc" >/dev/null && echo "detached instance profile from $iid (it had none before)"
fi

say "hub IAM stack"
aws cloudformation delete-stack --region "$REGION" --stack-name "${PREFIX}-hub-iam" 2>/dev/null && aws cloudformation wait stack-delete-complete --region "$REGION" --stack-name "${PREFIX}-hub-iam" && echo "hub IAM stack deleted"

rm -f "$STATE" "$STATE.publish"
say "leftovers tagged mdss:managed in $REGION (should be empty)"
aws resourcegroupstaggingapi get-resources --region "$REGION" --tag-filters Key=mdss:managed,Values=true --query 'ResourceTagMappingList[].ResourceARN' --output text | tr '\t' '\n'
