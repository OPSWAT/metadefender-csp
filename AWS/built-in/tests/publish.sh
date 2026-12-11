#!/usr/bin/env bash
# Publishes the package to an S3 bucket: the templates and the registrar zip the spoke stack loads
# its custom-resource code from. Lambda code must live in the function's region, so publish to one
# bucket per spoke region (StackSets: buckets named <prefix><region>, same key prefix in each).
#
#   tests/publish.sh <bucket> [key-prefix]      default prefix: mdss-aws-built-in/
#
# The zip key is content-hashed (registrar-<sha256[0:12]>.zip): a changed registrar is a new key,
# which is what makes CloudFormation redeploy the Lambda and re-run the registration on update.
# Prints the values to pass as parameters.
set -euo pipefail
cd "$(dirname "$0")/.."
bucket="${1:?bucket name}"
prefix="${2:-mdss-aws-built-in/}"
region="$(aws s3api get-bucket-location --bucket "$bucket" --query LocationConstraint --output text)"
[ "$region" = "None" ] && region=us-east-1

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cp spoke/lambda/registrar.py "$work/"
# fixed timestamp so the same source always gives the same zip, and therefore the same key
(cd "$work" && touch -t 202001010000 registrar.py && zip -q -X registrar.zip registrar.py)
sha="$(shasum -a 256 "$work/registrar.zip" | cut -c1-12)"
key="${prefix}registrar-${sha}.zip"

aws s3 cp "$work/registrar.zip" "s3://$bucket/$key" --only-show-errors
for t in hub/mdss-hub.yaml hub/mdss-hub-iam.yaml spoke/mdss-spoke.yaml stackset/mdss-spoke-stackset.yaml stackset/self-managed-roles.yaml; do
  aws s3 cp "$t" "s3://$bucket/${prefix}$(basename "$t")" --only-show-errors
done

base="https://${bucket}.s3.${region}.amazonaws.com/${prefix}"
echo "PackageBucketName=$bucket"
echo "RegistrarCodeKey=$key"
echo "SpokeTemplateUrl=${base}mdss-spoke.yaml"
echo "HubTemplateUrl=${base}mdss-hub.yaml"
echo "StackSetTemplateUrl=${base}mdss-spoke-stackset.yaml"
