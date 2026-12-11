#!/bin/bash
# First-time MDSS setup through the API: register the administrator, accept the EULA, activate the
# license online and finish onboarding. The state lives in the shared database, so once onboarding is
# done every later machine of the group only starts MDSS and this script does nothing; a setup that
# stopped halfway is finished by the next machine that runs it.
# Usage: mdss-onboarding.sh <env file with MDSS_ADMIN_USER, MDSS_ADMIN_PASSWORD, MDSS_ADMIN_EMAIL,
# MDSS_ACTIVATION_KEY>; the file is deleted once read.
set -euo pipefail

ENV_FILE=${1:-/etc/mdss/onboarding.env}
exec >>"${MDSS_ONBOARDING_LOG:-/var/log/mdss-onboarding.log}" 2>&1
log() { echo "[$(date '+%F %T')] $*"; }

# shellcheck disable=SC1090
. "$ENV_FILE"
rm -f "$ENV_FILE"

if ! command -v jq >/dev/null; then
  (apt-get update -qq && apt-get install -y -qq jq) || dnf install -y -q jq
fi

if grep -qs '^HTTPS_ACTIVE=yes' /etc/mdss/customer.env; then
  BASE=${MDSS_URL:-https://localhost}
else
  BASE=${MDSS_URL:-http://localhost}
fi

# Up to an hour: the first machine runs the database migrations. /api/readyz exists from MDSS 4.7.0.
ready=""
for _ in $(seq 1 360); do
  code=$(curl -sk -o /dev/null -w '%{http_code}' "$BASE/api/readyz" || true)
  if [ "$code" = 404 ]; then
    code=$(curl -sk -o /dev/null -w '%{http_code}' "$BASE/api/health" || true)
  fi
  if [ "$code" = 200 ]; then ready=1; break; fi
  sleep 10
done
if [ -z "$ready" ]; then log "MDSS did not become ready; onboarding skipped"; exit 1; fi

# The sign-in token comes back only as a cookie, and the API accepts it only as a cookie
JAR=$(mktemp)
trap 'rm -f "$JAR"' EXIT
api() { curl -sk --fail-with-body -b "$JAR" -c "$JAR" -H 'Content-Type: application/json' "$@"; }

status=$(api "$BASE/api/onboarding")
if [ "$(jq -r '.isOnboardingDone' <<<"$status")" = true ]; then
  log "MDSS is already set up; nothing to do"
  exit 0
fi

if [ "$(jq -r '.hasUserConfigured' <<<"$status")" = true ]; then
  log "The administrator exists; finishing the setup an earlier machine started"
else
  log "Registering the administrator $MDSS_ADMIN_USER"
  api -X POST "$BASE/api/user/register" -d "$(jq -n --arg u "$MDSS_ADMIN_USER" --arg p "$MDSS_ADMIN_PASSWORD" \
    --arg e "$MDSS_ADMIN_EMAIL" '{userName: $u, password: $p, email: $e, fullName: $u}')" >/dev/null
fi
api -X POST "$BASE/api/user/authenticate" -d "$(jq -n --arg u "$MDSS_ADMIN_USER" --arg p "$MDSS_ADMIN_PASSWORD" \
  '{userName: $u, password: $p}')" >/dev/null
if [ "$(jq -r '.isEulaAgreed' <<<"$status")" != true ]; then
  api -X POST "$BASE/api/onboarding/eula" -d '{}' >/dev/null
fi

# Activating again would take a second license seat; 0 is a valid license
validation=$(api "$BASE/api/settings/license/validation" | jq -r '.licenseValidation.validationResult // ""') || validation=""
if [ "$validation" = 0 ]; then
  log "The license is already active"
else
  log "Activating the license"
  api -X POST "$BASE/api/settings/admin/license/activate/online" \
    -d "$(jq -n --arg k "$MDSS_ACTIVATION_KEY" '{key: $k}')" >/dev/null
fi

api "$BASE/api/onboarding?newConfigSetup=true&newDefaultWorkflow=true" >/dev/null
api -X POST "$BASE/api/onboarding" -d '{}' >/dev/null

# Needed to release the seat if the group is ever deleted without a deactivation
deployment=$(api "$BASE/api/settings/admin/license" | jq -r '[.. | .deploymentId? // empty] | first // ""')
log "Onboarding finished; license deployment ID: $deployment"
