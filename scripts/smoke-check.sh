#!/usr/bin/env bash
# Post-apply smoke check for a Container App.
#
# "provisioningState == Succeeded" is not enough: the ARM resource can be
# created while the container never starts (wrong target port, crash loop).
# This script waits for the latest revision to be the ready revision and, when
# ingress is external, for the public endpoint to stop returning 5xx.
#
# An app-level ingress change (for example target_port) does not create a new
# revision. If the existing revision is still Unhealthy after two minutes, a
# single revision restart is triggered so it picks up the new ingress settings
# instead of waiting for Azure's next reconciliation cycle. The restart does
# not change infrastructure and cannot make a broken image healthy: the script
# still fails if the revision does not become healthy before the timeout.
#
# Usage: smoke-check.sh --name <app> --resource-group <rg> [--timeout 900]

set -euo pipefail

app=""
rg=""
timeout=900

while [[ $# -gt 0 ]]; do
  case "$1" in
    --name) app="$2"; shift 2 ;;
    --resource-group) rg="$2"; shift 2 ;;
    --timeout) timeout="$2"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

[[ -n "$app" && -n "$rg" ]] || { echo "usage: $0 --name <app> --resource-group <rg> [--timeout <seconds>]" >&2; exit 2; }

deadline=$((SECONDS + timeout))
start=$SECONDS
restarted=0
state=""; latest=""; ready=""; health=""; running=""
last=""

while (( SECONDS < deadline )); do
  mapfile -t vals < <(az containerapp show --name "$app" --resource-group "$rg" \
    --query '[properties.provisioningState, properties.latestRevisionName, properties.latestReadyRevisionName]' -o tsv)
  state=${vals[0]:-}; latest=${vals[1]:-}; ready=${vals[2]:-}
  health=$(az containerapp revision show --name "$app" --resource-group "$rg" --revision "$latest" \
    --query properties.healthState -o tsv 2>/dev/null || true)
  running=$(az containerapp revision show --name "$app" --resource-group "$rg" --revision "$latest" \
    --query properties.runningState -o tsv 2>/dev/null || true)

  last="provisioningState=${state} latest=${latest} ready=${ready} runningState=${running} healthState=${health}"
  echo "$last"

  if [[ "$state" == "Succeeded" && "$latest" == "$ready" && "$running" == "Running" && "$health" == "Healthy" ]]; then
    break
  fi

  if (( restarted == 0 && SECONDS - start >= 120 )) && [[ "$latest" == "$ready" && ( "$running" != "Running" || "$health" != "Healthy" ) ]]; then
    echo "Revision ${latest} is not healthy after $((SECONDS - start))s (${running}/${health}); restarting it once."
    az containerapp revision restart --name "$app" --resource-group "$rg" --revision "$latest" --output none || true
    restarted=1
  fi
  sleep 10
done

if [[ "$state" != "Succeeded" || -z "$latest" || "$latest" != "$ready" || "$running" != "Running" || "$health" != "Healthy" ]]; then
  echo "::error::Container App ${app} did not become ready within ${timeout}s (${last})."
  exit 1
fi

external=$(az containerapp show --name "$app" --resource-group "$rg" \
  --query properties.configuration.ingress.external -o tsv 2>/dev/null || true)
if [[ "$external" != "true" ]]; then
  echo "Ingress is not external; skipping HTTP check."
  exit 0
fi

fqdn=$(az containerapp show --name "$app" --resource-group "$rg" \
  --query properties.configuration.ingress.fqdn -o tsv)

http_deadline=$((SECONDS + 180))
while (( SECONDS < http_deadline )); do
  code=$(curl -sS --max-time 10 -o /dev/null -w '%{http_code}' "https://${fqdn}/" 2>/dev/null || true)
  echo "HTTP GET https://${fqdn}/ -> ${code:-no response}"
  if [[ "$code" =~ ^[1-4][0-9][0-9]$ ]]; then
    echo "Public endpoint responded with ${code}; treating the revision as reachable."
    exit 0
  fi
  sleep 10
done

echo "::error::Container App ${app} revision is running but https://${fqdn}/ returned no non-5xx response within 180s."
exit 1
