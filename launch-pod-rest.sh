#!/usr/bin/env bash
# Same thing through the Runpod REST API v2. Reads the key from your shell environment (RUNPOD_API_KEY); never stores it.
# Usage: RUNPOD_API_KEY=... TEMPLATE_ID=xxxx VOLUME_ID=yyyy ./launch-pod-rest.sh
set -euo pipefail
: "${RUNPOD_API_KEY:?export RUNPOD_API_KEY first}" "${TEMPLATE_ID:?}" "${VOLUME_ID:?}"
DC="${DATA_CENTER:-US-MD-1}"
curl -sS --request POST https://api.runpod.io/v2/pods \
  --header "Authorization: Bearer $RUNPOD_API_KEY" \
  --header 'Content-Type: application/json' \
  --data "{
    \"name\": \"open-webui\",
    \"templateId\": \"$TEMPLATE_ID\",
    \"cloud\": \"SECURE\",
    \"gpu\": {\"id\": \"NVIDIA A100-SXM4-80GB\", \"count\": 1},
    \"dataCenterIds\": [\"$DC\"],
    \"disk\": 80,
    \"mounts\": {\"network\": [{\"volumeId\": \"$VOLUME_ID\", \"path\": \"/workspace\"}]}
  }"
