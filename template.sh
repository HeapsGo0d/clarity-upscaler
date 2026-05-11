#!/bin/bash
# Clarity Upscaler RunPod Template Creator
# Creates a RunPod template with pre-configured settings for SD1.5 image upscaling
# Supports both local file generation and direct RunPod API deployment

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

DOCKER_IMAGE="heapsgo0d/clarity-upscaler:latest"
TEMPLATE_NAME="Clarity Upscaler Latest"
TEMPLATE_DESCRIPTION="ComfyUI SD1.5 diffusion-based image upscaler — Clarity workflow with TiledDiffusion, ControlNet Tile, ESRGAN pre-pass, and multiple checkpoint options"

CONTAINER_DISK_GB="${CONTAINER_DISK_GB:-30}"
VOLUME_GB="${VOLUME_GB:-0}"

DEPLOY_MODE="local"
if [[ "$1" == "--deploy" || "$1" == "-d" ]]; then
    DEPLOY_MODE="api"
fi

print_banner() {
    echo -e "${CYAN}"
    echo "╔═══════════════════════════════════════════╗"
    echo "║     ✨ CLARITY UPSCALER TEMPLATE         ║"
    echo "║     RunPod SD1.5 Image Upscaler           ║"
    echo "╚═══════════════════════════════════════════╝"
    echo -e "${NC}"
}

print_usage() {
    echo -e "${YELLOW}📋 Clarity Upscaler RunPod Template Creator${NC}"
    echo ""

    if [[ "$DEPLOY_MODE" == "api" ]]; then
        echo -e "${GREEN}🚀 API Deployment Mode${NC} - Will create template directly in RunPod"
        echo -e "${BLUE}Requirements:${NC}"
        echo "  • RunPod API key (set RUNPOD_API_KEY environment variable)"
        echo "  • curl command available"
        echo ""
    else
        echo -e "${BLUE}📁 Local File Mode${NC} - Will generate files for manual upload"
        echo -e "${YELLOW}💡 Tip: Use './template.sh --deploy' for automatic deployment${NC}"
        echo ""
    fi

    echo -e "${BLUE}What you'll configure:${NC}"
    echo "  • Upscaler model preset (clarity_bundle or custom)"
    echo "  • Optional extra CivitAI checkpoints or LoRAs"
    echo "  • API tokens for downloads (optional)"
    echo "  • Storage and security settings"
    echo ""
    echo -e "${GREEN}Template will include:${NC}"
    echo "  ✅ Pre-configured Docker image (heapsgo0d/clarity-upscaler)"
    echo "  ✅ Exposed ports (8188 for ComfyUI, 8080 for file browser)"
    echo "  ✅ Environment variables for model configuration"
    echo "  ✅ GPU support enabled"
    echo "  ✅ Clarity upscaler workflows pre-loaded"
    echo ""
}

check_api_requirements() {
    if [[ "$DEPLOY_MODE" == "api" ]]; then
        if [[ -z "$RUNPOD_API_KEY" ]]; then
            echo -e "${RED}❌ Error: RUNPOD_API_KEY environment variable not set${NC}"
            echo ""
            echo -e "${YELLOW}To use API deployment mode:${NC}"
            echo "1. Get your API key from RunPod → Settings → API Keys"
            echo "2. Export it: export RUNPOD_API_KEY=\"your_key_here\""
            echo "3. Run the script again: ./template.sh --deploy"
            echo ""
            echo -e "${BLUE}Or use local file mode: ./template.sh${NC}"
            exit 1
        fi

        if ! command -v curl &> /dev/null; then
            echo -e "${RED}❌ Error: curl command not found${NC}"
            exit 1
        fi

        if ! command -v jq &> /dev/null; then
            echo -e "${YELLOW}⚠️  jq not found — will show raw JSON and use a basic parser fallback${NC}"
        else
            echo -e "${GREEN}✅ jq detected — pretty JSON parsing enabled${NC}"
        fi

        echo -e "${GREEN}✅ API key found, deployment mode ready${NC}"
        echo ""
    fi
}

get_configuration() {
    echo -e "${YELLOW}🔧 Configuration Setup${NC}"
    echo ""

    echo -e "${BLUE}Version:${NC}"
    read -p "Enter version tag (e.g., v1.0.0) [latest]: " version_input
    VERSION_TAG=${version_input:-latest}

    if [[ "$VERSION_TAG" == "latest" ]]; then
        DOCKER_IMAGE="heapsgo0d/clarity-upscaler:latest"
        TEMPLATE_NAME="Clarity Upscaler Latest"
    else
        DOCKER_IMAGE="heapsgo0d/clarity-upscaler:$VERSION_TAG"
        TEMPLATE_NAME="Clarity Upscaler $VERSION_TAG"
    fi

    echo "  → Docker Image: $DOCKER_IMAGE"
    echo "  → Template Name: $TEMPLATE_NAME"
    echo ""

    echo -e "${BLUE}Model Preset:${NC}"
    echo "  1) Clarity bundle — recommended default (~5.3GB)"
    echo "     Realistic Vision V5.1 + DreamShaper 8 + ControlNet Tile + 5 ESRGAN upscalers"
    echo "  2) Custom (manual model key entry)"
    read -p "Select preset [1]: " model_preset

    case ${model_preset:-1} in
        1)
            HUGGINGFACE_MODELS="clarity_bundle"
            echo "  → Selected: Clarity bundle"
            ;;
        2)
            read -p "Enter model keys (comma-separated): " input_hf
            HUGGINGFACE_MODELS=${input_hf}
            echo "  → Selected: Custom"
            ;;
        *)
            HUGGINGFACE_MODELS="clarity_bundle"
            echo "  → Invalid selection, defaulting to clarity bundle"
            ;;
    esac
    echo ""

    echo -e "${BLUE}CivitAI Models (optional — extra checkpoints):${NC}"
    read -p "CivitAI model IDs [leave blank for none]: " input_civitai
    CIVITAI_MODELS=${input_civitai:-""}
    echo ""

    echo -e "${BLUE}CivitAI LoRAs (optional):${NC}"
    read -p "CivitAI LoRA IDs [leave blank for none]: " input_loras
    CIVITAI_LORAS=${input_loras:-""}
    echo ""

    echo -e "${BLUE}CivitAI VAEs (optional):${NC}"
    read -p "CivitAI VAE IDs [leave blank for none]: " input_vaes
    CIVITAI_VAES=${input_vaes:-""}
    echo ""

    echo -e "${BLUE}Security Settings:${NC}"
    read -p "File browser password [runpod]: " input_password
    FILEBROWSER_PASSWORD=${input_password:-runpod}
    echo ""

    echo -e "${BLUE}Storage Note:${NC}"
    echo "  • Volume 0GB = Ephemeral (models download each time, ~5.3GB, ~3-5 min)"
    echo "  • Volume >0GB = Persistent (models survive restarts)"
    echo ""

    echo -e "${BLUE}Disk Settings:${NC}"
    read -p "Container disk size in GB [${CONTAINER_DISK_GB}]: " tmp_disk
    CONTAINER_DISK_GB=${tmp_disk:-$CONTAINER_DISK_GB}
    read -p "Default volume size in GB (0 = ephemeral) [${VOLUME_GB}]: " tmp_vol
    VOLUME_GB=${tmp_vol:-$VOLUME_GB}
    echo ""
}

make_storage_note() {
    if [[ "$VOLUME_GB" =~ ^[0-9]+$ ]] && (( VOLUME_GB > 0 )); then
        echo "Persistent volume ${VOLUME_GB}GB (models survive restarts)"
    else
        echo "Ephemeral volume (0GB; models redownload each start)"
    fi
}

generate_template() {
    cat > clarity_template.json << EOF
{
  "name": "$TEMPLATE_NAME",
  "description": "$TEMPLATE_DESCRIPTION",
  "dockerImage": "$DOCKER_IMAGE",
  "ports": [
    {
      "privatePort": 8188,
      "publicPort": 8188,
      "type": "http",
      "description": "ComfyUI Web Interface"
    },
    {
      "privatePort": 8080,
      "publicPort": 8080,
      "type": "http",
      "description": "File Browser"
    }
  ],
  "volumeMounts": [
    {
      "containerPath": "/workspace",
      "name": "workspace"
    }
  ],
  "environmentVariables": [
    {
      "key": "HUGGINGFACE_MODELS",
      "value": "$HUGGINGFACE_MODELS",
      "description": "Model bundle key. Default: clarity_bundle (~5.3GB)"
    },
    {
      "key": "CIVITAI_MODELS",
      "value": "$CIVITAI_MODELS",
      "description": "Comma-separated CivitAI checkpoint model version IDs (optional)"
    },
    {
      "key": "CIVITAI_LORAS",
      "value": "$CIVITAI_LORAS",
      "description": "Comma-separated CivitAI LoRA model version IDs (optional)"
    },
    {
      "key": "CIVITAI_VAES",
      "value": "$CIVITAI_VAES",
      "description": "Comma-separated CivitAI VAE model version IDs (optional)"
    },
    {
      "key": "CIVITAI_TOKEN",
      "value": "",
      "description": "CivitAI API token (optional, for gated models)"
    },
    {
      "key": "HF_TOKEN",
      "value": "",
      "description": "HuggingFace API token (optional, for private repos)"
    },
    {
      "key": "FILEBROWSER_PASSWORD",
      "value": "$FILEBROWSER_PASSWORD",
      "description": "Password for file browser access"
    }
  ],
  "startScript": "bash /workspace/scripts/startup.sh"
}
EOF
}

generate_instructions() {
    cat > RUNPOD_USAGE.md << EOF
# ✨ Clarity Upscaler RunPod Deployment Guide

## Quick Start

1. **Import Template** (or use \`./template.sh --deploy\` for direct API deployment):
   - Go to RunPod Templates → New Template
   - Upload the \`clarity_template.json\` file

2. **Deploy Pod**:
   - Select Clarity Upscaler template
   - Choose GPU (RTX 3090 / 4090 / 5090 — any 8GB+ GPU works)
   - Add network volume for persistent model storage (optional)
   - Deploy!

## Access URLs

- **ComfyUI**: \`http://[your-pod-id]-8188.proxy.runpod.net\`
- **File Browser**: \`http://[your-pod-id]-8080.proxy.runpod.net\`
  - Username: \`admin\`
  - Password: \`$FILEBROWSER_PASSWORD\`

## Model Configuration

Set \`HUGGINGFACE_MODELS=clarity_bundle\` to download all required models (~5.3GB):

| Model | Size | Purpose |
|-------|------|---------|
| Realistic Vision V5.1 fp16 | ~2.1GB | Default checkpoint — identity-preserving |
| DreamShaper 8 | ~2.1GB | Creative checkpoint — stylised detail |
| ControlNet Tile fp16 | ~723MB | Spatial tile conditioning |
| 4xLSDIR | ~67MB | ESRGAN pre-pass upscaler |
| 4x-UltraSharp | ~67MB | ESRGAN pre-pass upscaler |
| 4x_NMKD-Siax | ~67MB | ESRGAN pre-pass upscaler |
| 4x_foolhardy_Remacri | ~67MB | ESRGAN pre-pass upscaler |
| 4xNomos8kDAT | ~67MB | ESRGAN pre-pass upscaler |

Individual keys also work: \`realistic_vision_v5\`, \`dreamshaper_8\`, \`controlnet_tile_sd15\`, \`4x_lsdir\`, etc.

## Environment Variables

| Variable | Description | Default |
|----------|-------------|---------|
| \`HUGGINGFACE_MODELS\` | Model bundle or comma-separated keys | \`clarity_bundle\` |
| \`HF_TOKEN\` | HuggingFace API token (optional) | — |
| \`CIVITAI_MODELS\` | Extra CivitAI checkpoint IDs | — |
| \`CIVITAI_LORAS\` | CivitAI LoRA IDs | — |
| \`CIVITAI_TOKEN\` | CivitAI API token | — |
| \`FILEBROWSER_PASSWORD\` | File browser login password | \`runpod\` |
| \`FORCE_MODEL_SYNC\` | Re-download all models on start | \`false\` |
| \`ENABLE_CONTROLNET_AUX\` | Install ControlNet preprocessors on first boot | \`0\` |

## Workflows

Two workflows are pre-loaded in ComfyUI:

- **img_clarity_upscale** — Standard clarity upscale with ESRGAN pre-pass + ControlNet Tile
- **img_clarity_upscale_detail** — Portrait/detail mode with tighter settings

## Restarting ComfyUI

### Soft Restart (Models Preserved)
\`\`\`bash
/workspace/scripts/restart-comfyui.sh
\`\`\`

### Hard Stop (Triggers Nuke)
\`\`\`bash
/workspace/scripts/stop-pod.sh
\`\`\`

| Action | Models | Container | Nuke |
|--------|--------|-----------|------|
| Soft Restart | ✅ Preserved | Running | ❌ No |
| Hard Stop | ❌ Deleted | Exits | ✅ Yes |
| Crash | ✅ Preserved | Running | ❌ No |

## Troubleshooting

\`\`\`bash
tail -f /tmp/clarity_startup.log
\`\`\`

- **Models not downloading**: Verify \`HUGGINGFACE_MODELS=clarity_bundle\`
- **ComfyUI not responding**: Run \`/workspace/scripts/restart-comfyui.sh\`
- **Want to re-download models**: Set \`FORCE_MODEL_SYNC=true\` and restart pod
- **Storage: $(make_storage_note)** (Container: ${CONTAINER_DISK_GB}GB disk, ${VOLUME_GB}GB volume)

---
**✨ Ready to upscale with Clarity!**
EOF
}

print_summary() {
    echo -e "${GREEN}📋 Template Configuration Summary:${NC}"
    echo ""
    echo -e "${BLUE}Template Details:${NC}"
    echo "  Name: $TEMPLATE_NAME"
    echo "  Docker Image: $DOCKER_IMAGE"
    echo "  Storage: $(make_storage_note)"
    echo ""
    echo -e "${BLUE}Model Configuration:${NC}"
    echo "  Model Preset: ${HUGGINGFACE_MODELS:-'None specified'}"
    echo "  CivitAI Models: ${CIVITAI_MODELS:-'None'}"
    echo "  CivitAI LoRAs: ${CIVITAI_LORAS:-'None'}"
    echo "  CivitAI VAEs: ${CIVITAI_VAES:-'None'}"
    echo ""
    echo -e "${BLUE}Access:${NC}"
    echo "  ComfyUI: http://[pod-id]-8188.proxy.runpod.net"
    echo "  File Browser: http://[pod-id]-8080.proxy.runpod.net"
    echo "  File Browser Login: admin / $FILEBROWSER_PASSWORD"
    echo ""
}

deploy_template() {
    echo -e "${YELLOW}🚀 Deploying template to RunPod...${NC}"

    HAS_JQ=true
    if ! command -v jq &>/dev/null; then
        HAS_JQ=false
        echo -e "${YELLOW}⚠️ jq not found — responses will be raw JSON with basic parsing${NC}"
        echo ""
    fi

    local STORAGE_NOTE
    STORAGE_NOTE="$(make_storage_note)"

    local api_payload=$(cat << EOF
{
  "name": "$TEMPLATE_NAME",
  "imageName": "$DOCKER_IMAGE",
  "containerDiskInGb": $CONTAINER_DISK_GB,
  "volumeInGb": $VOLUME_GB,
  "volumeMountPath": "/workspace",
  "dockerArgs": "",
  "ports": "8188/http,8080/http",
  "readme": "# $TEMPLATE_NAME\\n\\n$TEMPLATE_DESCRIPTION\\n\\n## Configuration\\n- Model Preset: $HUGGINGFACE_MODELS\\n- CivitAI Models: ${CIVITAI_MODELS:-none}\\n- Storage: ${STORAGE_NOTE} (${CONTAINER_DISK_GB}GB container disk, ${VOLUME_GB}GB volume)",
  "env": [
    {"key": "HUGGINGFACE_MODELS", "value": "$HUGGINGFACE_MODELS"},
    {"key": "CIVITAI_MODELS", "value": "$CIVITAI_MODELS"},
    {"key": "CIVITAI_LORAS", "value": "$CIVITAI_LORAS"},
    {"key": "CIVITAI_VAES", "value": "$CIVITAI_VAES"},
    {"key": "CIVITAI_TOKEN", "value": "{{ RUNPOD_SECRET_civitai.com }}"},
    {"key": "HF_TOKEN", "value": "{{ RUNPOD_SECRET_huggingface.co }}"},
    {"key": "FILEBROWSER_PASSWORD", "value": "$FILEBROWSER_PASSWORD"}
  ]
}
EOF
)

    echo -e "${BLUE}Sending request to RunPod API...${NC}"

    local response=$(curl -s -X POST \
        "https://api.runpod.io/graphql" \
        -H "Content-Type: application/json" \
        -H "Authorization: Bearer $RUNPOD_API_KEY" \
        -d "$(cat << EOF
{
  "query": "mutation saveTemplate(\$input: SaveTemplateInput!) { saveTemplate(input: \$input) { id name imageName } }",
  "variables": {
    "input": $api_payload
  }
}
EOF
)")

    if echo "$response" | grep -q '"errors"'; then
        echo -e "${RED}❌ API Error:${NC}"
        if $HAS_JQ; then
            echo "$response" | jq -r '.errors[0].message'
        else
            echo "$response"
        fi
        return 1
    fi

    local template_id
    local template_name
    if $HAS_JQ; then
        template_id=$(echo "$response" | jq -r '.data.saveTemplate.id')
        template_name=$(echo "$response" | jq -r '.data.saveTemplate.name')
    else
        template_id=$(echo "$response" | grep -o '"id":"[^"]*' | head -n1 | cut -d'"' -f4)
        template_name=$(echo "$response" | grep -o '"name":"[^"]*' | head -n1 | cut -d'"' -f4)
    fi

    if [[ -n "$template_id" && "$template_id" != "null" ]]; then
        echo -e "${GREEN}✅ Template deployed successfully!${NC}"
        echo -e "${BLUE}Template ID:${NC} $template_id"
        echo -e "${BLUE}Template Name:${NC} $template_name"
        echo -e "${BLUE}RunPod Console:${NC} https://runpod.io/console/user/templates"
        return 0
    else
        echo -e "${RED}❌ Failed to deploy template${NC}"
        echo -e "${YELLOW}Response:${NC} $response"
        return 1
    fi
}

main() {
    print_banner
    print_usage
    check_api_requirements

    echo -e "${YELLOW}Press Enter to continue with template creation...${NC}"
    read

    get_configuration

    echo -e "${YELLOW}🔨 Generating template files...${NC}"
    generate_template
    generate_instructions
    print_summary

    if [[ "$DEPLOY_MODE" == "api" ]]; then
        echo -e "${YELLOW}🚀 Deploying to RunPod...${NC}"
        if deploy_template; then
            echo ""
            echo -e "${GREEN}✅ Template deployed successfully!${NC}"
            echo ""
            echo -e "${YELLOW}Next Steps:${NC}"
            echo "  1. Go to RunPod Console → Templates"
            echo "  2. Find your '$TEMPLATE_NAME' template"
            echo "  3. Deploy a pod using your new template"
            echo "  4. Access ComfyUI at http://[pod-id]-8188.proxy.runpod.net"
            echo "  5. Manage files at http://[pod-id]-8080.proxy.runpod.net"
        else
            echo ""
            echo -e "${YELLOW}⚠️  API deployment failed, but local files were created${NC}"
            echo -e "${BLUE}You can still upload clarity_template.json manually${NC}"
        fi
    else
        echo -e "${GREEN}✅ Template files created successfully!${NC}"
        echo ""
        echo -e "${BLUE}Generated Files:${NC}"
        echo "  📄 clarity_template.json - RunPod template definition"
        echo "  📖 RUNPOD_USAGE.md - Deployment and usage guide"
        echo ""
        echo -e "${YELLOW}Next Steps:${NC}"
        echo "  1. Upload clarity_template.json to RunPod Templates"
        echo "  2. Deploy a pod using your new template"
        echo "  3. Access ComfyUI at http://[pod-id]-8188.proxy.runpod.net"
        echo "  4. Manage files at http://[pod-id]-8080.proxy.runpod.net"
        echo ""
        echo -e "${BLUE}💡 Tip: Use './template.sh --deploy' for automatic deployment${NC}"
    fi

    echo ""
    echo -e "${GREEN}✨ Happy upscaling with Clarity!${NC}"
}

main "$@"
