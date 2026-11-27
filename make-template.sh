#!/usr/bin/env bash
# Builds the template env values (including start.sh embedded as base64) so you can paste them into the
# Runpod console, or create the template with runpodctl:   ./make-template.sh --create
# Re-run this and update the template whenever you edit start.sh.
# No API key is stored in this file. `--create` uses whatever `runpodctl config` already has on your machine.
set -euo pipefail
cd "$(dirname "$0")"

IMAGE="ghcr.io/open-webui/open-webui:ollama"
START_CMD='bash -c '"'"'echo "$START_SH_B64" | base64 -d > /tmp/start.sh && exec bash /tmp/start.sh'"'"''
START_CMD_CSV='bash,-c,echo "$START_SH_B64" | base64 -d > /tmp/start.sh && exec bash /tmp/start.sh'

B64=$(base64 -w0 start.sh 2>/dev/null || base64 start.sh | tr -d '\n')

python3 - "$B64" <<'PY'
import json, sys
env = {
  "START_SH_B64": sys.argv[1],
  "OLLAMA_MODELS": "/workspace/ollama",
  "DATA_DIR": "/workspace/open-webui",
  "PRELOAD_MODELS": "olmo2:latest gpt-oss-safeguard:latest",
  "DEFAULT_MODELS": "olmo2:latest",
  "ENABLE_WEB_SEARCH": "false",
  "ENABLE_CODE_INTERPRETER": "false",
  "ENABLE_CODE_EXECUTION": "false",
  "ENABLE_MEMORIES": "false",
  "USER_PERMISSIONS_FEATURES_WEB_SEARCH": "false",
  "USER_PERMISSIONS_FEATURES_CODE_INTERPRETER": "false",
  "USER_PERMISSIONS_WORKSPACE_TOOLS_ACCESS": "false",
  "ENABLE_OPENAI_API": "false",
  "OLLAMA_KEEP_ALIVE": "30m",
  "OLLAMA_CONTEXT_LENGTH": "32768",
}
json.dump(env, open("template-env.json", "w"), indent=2)
with open("template-env.txt", "w") as f:
    for k, v in env.items():
        f.write(f"{k}={v}\n")
PY
echo "Wrote template-env.json and template-env.txt ($(wc -c < template-env.json) bytes)."
echo
echo "Image:          $IMAGE"
echo "Start command:  $START_CMD"
echo "Ports:          8080/http, 11434/http"
echo "Container disk: 80 GB    Volume disk: 0 GB (network volume is attached at deploy time)    Mount: /workspace"

if [ "${1:-}" = "--create" ]; then
  command -v runpodctl >/dev/null || { echo "runpodctl not installed"; exit 1; }
  runpodctl template create \
    --name "Open WebUI + Ollama (A100)" \
    --image "$IMAGE" \
    --container-disk-in-gb 80 \
    --volume-mount-path /workspace \
    --ports "8080/http,11434/http" \
    --port-labels "8080=open-webui,11434=ollama" \
    --docker-start-cmd "$START_CMD_CSV" \
    --env "$(cat template-env.json)"
  echo "Template created. Find its id with:  runpodctl template search \"Open WebUI\""
fi
