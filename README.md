# ✨ Clarity Upscaler

ComfyUI image upscaler built on SD1.5 with TiledDiffusion, ControlNet Tile, and ESRGAN pre-pass. Designed for RunPod — CUDA 13.0, ~8–10GB image, minimal footprint.

## Workflows

| Workflow | Use Case |
|----------|----------|
| `img_clarity_upscale` | Standard upscale — ESRGAN pre-pass → TiledDiffusion → ControlNet Tile |
| `img_clarity_upscale_detail` | Portrait/detail mode — tighter denoise, smaller tile overlap |

## Quick Start

**1. Deploy on RunPod**

Use template tag `heapsgo0d/clarity-upscaler:latest` or run the template creator:

```bash
./template.sh           # interactive — generates clarity_template.json for manual upload
./template.sh --deploy  # interactive — deploys directly via RunPod API
```

**2. Set environment variables** when launching your pod:

| Variable | Value | Notes |
|----------|-------|-------|
| `HUGGINGFACE_MODELS` | `clarity_bundle` | Downloads all required models (~5.3GB) |
| `FILEBROWSER_PASSWORD` | your password | File browser login |
| `HF_TOKEN` | (optional) | HuggingFace token for gated repos |
| `CIVITAI_TOKEN` | (optional) | CivitAI token for gated models |

**3. Access services** once the pod is running:

- **ComfyUI**: `http://[pod-id]-8188.proxy.runpod.net`
- **File Browser**: `http://[pod-id]-8080.proxy.runpod.net` (admin / your password)

## Models

### `clarity_bundle` (~5.3GB total)

| Key | Model | Size | Purpose |
|-----|-------|------|---------|
| `realistic_vision_v5` | Realistic Vision V5.1 fp16 | ~2.1GB | Default checkpoint — identity-preserving |
| `dreamshaper_8` | DreamShaper 8 | ~2.1GB | Creative checkpoint — stylised detail |
| `controlnet_tile_sd15` | ControlNet Tile fp16 | ~723MB | Spatial tile conditioning |
| `4x_lsdir` | 4xLSDIR | ~67MB | ESRGAN upscaler |
| `4x_ultrasharp` | 4x-UltraSharp | ~67MB | ESRGAN upscaler |
| `4x_nmkd_siax` | 4x_NMKD-Siax | ~67MB | ESRGAN upscaler |
| `4x_remacri` | 4x_foolhardy_Remacri | ~67MB | ESRGAN upscaler |
| `4x_nomos8k` | 4xNomos8kDAT | ~67MB | ESRGAN upscaler |

You can also pass individual keys or the generic HuggingFace format (`repo:filename:subdir`) via `HUGGINGFACE_MODELS`.

## Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `HUGGINGFACE_MODELS` | — | Model bundle key (e.g. `clarity_bundle`) or comma-separated keys |
| `CIVITAI_MODELS` | — | Extra CivitAI checkpoint IDs |
| `CIVITAI_LORAS` | — | CivitAI LoRA IDs |
| `CIVITAI_VAES` | — | CivitAI VAE IDs |
| `CIVITAI_TOKEN` | — | CivitAI API token |
| `HF_TOKEN` | — | HuggingFace API token |
| `FILEBROWSER_PASSWORD` | `runpod` | File browser login password |
| `COMFYUI_PORT` | `8188` | ComfyUI listen port |
| `FILEBROWSER_PORT` | `8080` | File browser listen port |
| `FORCE_MODEL_SYNC` | `false` | Re-download all models on start |
| `ENABLE_MANAGER_UI` | `true` | Show ComfyUI-Manager UI (slightly slower load) |
| `ENABLE_CONTROLNET_AUX` | `0` | Install ControlNet preprocessors on first boot |
| `COMFY_FLAGS` | `--preview-method auto --enable-cors-header` | Extra ComfyUI startup flags |

## Custom Nodes

Baked into the image:

- **ComfyUI-Manager** — node management
- **ComfyUI-TiledDiffusion** — tiled multi-diffusion sampling for large images (shiimizu fork)

Optional (installed on first boot if env var is set):

- **comfyui_controlnet_aux** — ControlNet preprocessors including Tile (`ENABLE_CONTROLNET_AUX=1`)

## Pod Management

```bash
# Soft restart — reloads ComfyUI, models preserved
/workspace/scripts/restart-comfyui.sh

# Hard stop — exits container and runs nuclear cleanup
/workspace/scripts/stop-pod.sh

# Startup log
tail -f /tmp/clarity_startup.log
```

## Storage

- **Ephemeral (0GB volume)**: Models download on every start (~3–5 min for clarity_bundle)
- **Persistent (volume ≥ 10GB)**: Models survive pod restarts; recommended for repeated use

Container disk: 20–30GB is sufficient for the ~8–10GB image + 5.3GB models + output images.

## Build

Triggered automatically on version tags (`v*`) via GitHub Actions → Docker Hub `heapsgo0d/clarity-upscaler`.

```bash
git tag v1.0.1
git push origin v1.0.1
```

Base image: `nvidia/cuda:13.0.3-cudnn-runtime-ubuntu24.04`  
PyTorch: nightly cu130
