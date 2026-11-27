# One-click Open WebUI + Ollama on Runpod

Launch a pod and get Open WebUI with **OLMo 2** and **GPT-OSS Safeguard** already loaded, tools and web search off,
default model set, and your admin login kept between pods. No API keys are stored anywhere in these files.

## What you get

| Item | Value |
| --- | --- |
| GPU | A100 SXM 80 GB (`NVIDIA A100-SXM4-80GB`), Secure Cloud |
| Image | `ghcr.io/open-webui/open-webui:ollama` (official, Open WebUI + Ollama in one image; no custom Dockerfile needed) |
| Models | `olmo2:latest` (= `olmo2:7b`, 4.5 GB, 4K ctx) and `gpt-oss-safeguard:latest` (= `gpt-oss-safeguard:20b`, 14 GB, 128K ctx). About 18.5 GB total. Tags and sizes checked on ollama.com/library. |
| Persistence | Network volume mounted at `/workspace`. `OLLAMA_MODELS=/workspace/ollama`, `DATA_DIR=/workspace/open-webui` |
| Ports | `8080/http` (Open WebUI), `11434/http` (Ollama API) |
| Default model | `olmo2:latest` |

First boot downloads the models (a few minutes). Every later boot sees them on the volume and goes straight to Open WebUI.

## Files

- `start.sh`: starts `ollama serve`, waits for it, pulls missing models, then starts Open WebUI.
- `make-template.sh`: embeds `start.sh` into the template env (`START_SH_B64`) and writes `template-env.txt` / `template-env.json` to paste or use. `--create` also creates the template with `runpodctl`.
- `template-env.txt`: the exact env vars to paste into the template (already generated).
- `launch-pod.sh` / `launch-pod-rest.sh`: optional command-line launch from the template.
- `Dockerfile`: optional fallback only (bake `start.sh` into your own image). Not needed.

Why `START_SH_B64`: a Runpod template can't hold files, and the official image doesn't contain `start.sh`. The script is stored base64 in one env var, and the start command decodes and runs it. If you ever edit `start.sh`, run `./make-template.sh` and paste the new `START_SH_B64`.

---

## Part 1: Create the network volume (once)

1. Open https://console.runpod.io and click **Storage** in the left sidebar.
2. Click **New Network Volume**.
3. **Data center**: choose **US-MD-1** (where your current pod is). Check that **A100 SXM** shows as available there. If it doesn't, pick another data center that has it, because a volume only works in its own data center.
4. **Name**: `openwebui-data`.
5. **Size**: `100` GB (about $7/month at $0.07/GB; models need about 18.5 GB, the rest is headroom for chats, files and more models). You can grow a volume later but not shrink it.
6. **Storage tier**: Standard is fine.
7. Click **Create Network Volume**.

## Part 2: Create the template (once)

1. Left sidebar: **Templates**, then **My Templates** (or "Manage" > Templates), then **New Template**.
2. Fill in:

| Field | Value |
| --- | --- |
| Template name | `Open WebUI + Ollama (A100)` |
| Template type / compute | Pod, NVIDIA GPU |
| Container image | `ghcr.io/open-webui/open-webui:ollama` |
| Container start command | `bash -c 'echo "$START_SH_B64" \| base64 -d > /tmp/start.sh && exec bash /tmp/start.sh'` (in the console type a plain `\|` as `|`, no backslash) |
| Container disk | `80` GB |
| Volume disk | `0` GB (the network volume replaces it) |
| Volume mount path | `/workspace` |
| Expose HTTP ports | `8080, 11434` |
| Expose TCP ports | leave empty |

3. **Environment variables**: add each line of `template-env.txt` as a key and value (`START_SH_B64` first; it's a long string, paste all of it). Full list:

```
START_SH_B64=<contents from template-env.txt>
OLLAMA_MODELS=/workspace/ollama
DATA_DIR=/workspace/open-webui
PRELOAD_MODELS=olmo2:latest gpt-oss-safeguard:latest
DEFAULT_MODELS=olmo2:latest
ENABLE_WEB_SEARCH=false
ENABLE_CODE_INTERPRETER=false
ENABLE_CODE_EXECUTION=false
ENABLE_MEMORIES=false
USER_PERMISSIONS_FEATURES_WEB_SEARCH=false
USER_PERMISSIONS_FEATURES_CODE_INTERPRETER=false
USER_PERMISSIONS_WORKSPACE_TOOLS_ACCESS=false
ENABLE_OPENAI_API=false
OLLAMA_KEEP_ALIVE=30m
OLLAMA_CONTEXT_LENGTH=32768
```

Easiest paste: `cat /workspace/runpod-openwebui/template-env.txt`, or open the file and copy each line.

4. Click **Save Template**.

## Part 3: Launch a pod (every time)

1. Left sidebar: **Pods**, then **Deploy**.
2. Under **Network Volume**, pick `openwebui-data`. The GPU list now only shows machines in that data center.
3. Select **A100 SXM** (80 GB), 1 GPU. Make sure **Secure Cloud** is selected.
4. Click **Change Template** and choose **Open WebUI + Ollama (A100)**.
5. Leave the container disk at 80 GB and click **Deploy On-Demand**.
6. Open the pod, click **Logs** and watch for `Starting Open WebUI`. First boot also shows the model downloads.
7. In **Connect**, click the **HTTP Service :8080** link. That's Open WebUI.
8. **First time only**: Open WebUI asks you to create the admin account (the first account becomes admin). It's saved in `/workspace/open-webui`, so you'll never repeat it. After that, in Admin Panel > Settings > General, turn **off** "Enable New Sign Ups" because the URL is reachable by anyone who has it.

Settings are applied on the first launch (default model, tools off, web search off). After that Open WebUI keeps whatever is saved in its own database, so changes you make in the Admin Panel stick, and editing the env vars later won't override them (see Caveats).

## Optional: launch from the command line

Install and configure `runpodctl` once on your computer (`runpodctl config --apiKey <your key>` stores it locally; don't paste your key into these files or chats). Then:

```bash
# one-time: create the template from this folder
./make-template.sh --create

runpodctl template search "Open WebUI"        # note the template id
runpodctl network-volume list                 # note the volume id

# every time: one-liner
runpodctl pod create --name open-webui --template-id <TEMPLATE_ID> \
  --gpu-id "NVIDIA A100-SXM4-80GB" --cloud-type SECURE \
  --data-center-ids US-MD-1 --network-volume-id <VOLUME_ID> --container-disk-in-gb 80
```

Or `TEMPLATE_ID=... VOLUME_ID=... ./launch-pod.sh`. A REST API version is in `launch-pod-rest.sh` (reads `RUNPOD_API_KEY` from your shell).

Your Open WebUI URL is `https://<POD_ID>-8080.proxy.runpod.net` and the Ollama API is `https://<POD_ID>-11434.proxy.runpod.net`.

## Stopping to save money

GPU billing stops as soon as the pod stops. The network volume keeps your models, chats and admin login, and costs **$0.07/GB/month** while the pod is stopped or deleted (100 GB is about $7/month; verified on docs.runpod.io/pods/pricing). A stopped pod's container disk isn't charged.

- **Stop**: Pods > expand your pod > **Stop** (square icon), or `runpodctl pod stop <POD_ID>`.
- **Terminate** (trash icon, or `runpodctl pod delete <POD_ID>`): same savings, and the volume data is still kept. Terminating is usually better: next time you deploy fresh from the template and can get any available A100 SXM, whereas restarting a stopped pod can come back with zero GPUs if its host is busy.
- Don't let your account balance hit $0. Pods with a network volume get stopped, and unpaid volume storage can eventually be deleted.
- Only delete the **network volume** itself when you want everything gone.

## Customising

- **More or different models**: change `PRELOAD_MODELS` in the template (space separated), for example add `olmo-3:7b` (4.5 GB; Olmo 3, newer than OLMo 2). New models are pulled on the next boot.
- **Different default model**: after first launch use Admin Panel > Settings > Models (or set `DEFAULT_MODELS` and a fresh `DATA_DIR`).
- **Keep Ollama private**: add env `OLLAMA_BIND=127.0.0.1` (then port 11434 isn't reachable through the proxy; Open WebUI still works).
- **Logs**: `/workspace/logs/ollama-serve.log` on the volume.

## Caveats

- **Settings apply once.** Open WebUI's `ConfigVar` settings (`DEFAULT_MODELS`, `ENABLE_WEB_SEARCH`, `DEFAULT_MODEL_PARAMS`, and so on) are saved to the database on first launch; later env changes are ignored. To force env values every boot set `ENABLE_PERSISTENT_CONFIG=false`, but then Admin Panel changes won't be saved.
- **"Disable tools"** is done at several levels: web search, code interpreter/execution and memory turned off; workspace Tools access off; model default `function_calling` set to `default` (not native); `builtin_tools` capability off in default model metadata. The `builtin_tools` key comes from the current Open WebUI docs' capability list; if the "Builtin Tools" toggle still shows on in a model's Advanced/Features panel, switch it off once there and it persists.
- **Port 11434 is public** to anyone who knows your pod URL (no auth on Ollama). Use `OLLAMA_BIND=127.0.0.1` if you don't need the API.
- **Context length** is capped at 32768 by `OLLAMA_CONTEXT_LENGTH` so models load quickly on an 80 GB card. Change it if you want more (OLMo 2 only supports 4K anyway).
- **Image tag is rolling.** `:ollama` follows the latest Open WebUI release. To pin, use a version tag such as `ghcr.io/open-webui/open-webui:v<version>-ollama` (check the tags on GitHub).
- **Secrets:** don't put an admin password in plain template env vars. If you ever want auto-created admin, use Runpod Secrets (`{{ RUNPOD_SECRET_name }}`) with `WEBUI_ADMIN_EMAIL` / `WEBUI_ADMIN_PASSWORD`.
- **Tag note:** the plain `olmo2:latest` is the 7B model. Ollama also has `olmo-3` (newer). Confirm which one you want if "Olmo 2" in your screenshot was meant as Olmo 3.
- Not tested on a live pod (no Runpod account access from here). `start.sh` was tested with stubbed `ollama`/`curl` for the first-boot and later-boot paths; the first real launch is the real test, so watch the pod logs.
