#!/usr/bin/env bash
# Launch a pod from your saved template, attached to your network volume, on Secure Cloud A100 SXM.
# Usage: TEMPLATE_ID=xxxx VOLUME_ID=yyyy ./launch-pod.sh
# Needs runpodctl configured once (`runpodctl config --apiKey ...`) - this script never contains a key.
set -euo pipefail
: "${TEMPLATE_ID:?set TEMPLATE_ID (runpodctl template search \"Open WebUI\")}"
: "${VOLUME_ID:?set VOLUME_ID (runpodctl network-volume list)}"
DC="${DATA_CENTER:-US-MD-1}"

runpodctl pod create \
  --name "open-webui" \
  --template-id "$TEMPLATE_ID" \
  --gpu-id "NVIDIA A100-SXM4-80GB" \
  --cloud-type SECURE \
  --data-center-ids "$DC" \
  --network-volume-id "$VOLUME_ID" \
  --container-disk-in-gb 80
