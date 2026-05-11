#!/usr/bin/env python3
"""
HuggingFace downloader for Clarity Upscaler.
Uses aria2c for reliable downloads with direct model URLs.
SD1.5 clarity stack: checkpoints, ControlNet Tile, and ESRGAN upscalers.
"""

import os
import sys
import argparse
from pathlib import Path
from typing import Dict, List, Optional

from download_utils import log, download_with_aria2, validate_huggingface_repo, validate_models_list

CLARITY_MODELS = {
    # Checkpoints
    'dreamshaper_8': {
        'url': 'https://huggingface.co/Lykon/DreamShaper/resolve/main/DreamShaper_8_pruned.safetensors',
        'filename': 'DreamShaper_8_pruned.safetensors',
        'subdir': 'checkpoints'
    },
    # Realistic Vision V5.1 fp16 — identity-preserving SD1.5 checkpoint (~2.1GB, no VAE)
    # noVAE version — ComfyUI uses its built-in SD1.5 VAE
    'realistic_vision_v5': {
        'url': 'https://huggingface.co/SG161222/Realistic_Vision_V5.1_noVAE/resolve/main/Realistic_Vision_V5.1_fp16-no-ema.safetensors',
        'filename': 'Realistic_Vision_V5.1_fp16-no-ema.safetensors',
        'subdir': 'checkpoints'
    },
    # ControlNet Tile fp16 — spatial tile conditioning for SD1.5 (~723MB)
    # fp16 safetensors from comfyanonymous mirror — no HF_TOKEN required
    'controlnet_tile_sd15': {
        'url': 'https://huggingface.co/comfyanonymous/ControlNet-v1-1_fp16_safetensors/resolve/main/control_v11f1e_sd15_tile_fp16.safetensors',
        'filename': 'control_v11f1e_sd15_tile_fp16.safetensors',
        'subdir': 'controlnet'
    },
    # ESRGAN upscale models for Clarity pre-stage (~60-80MB each)
    '4x_lsdir': {
        'url': 'https://huggingface.co/LS110824/upscale/resolve/main/4xLSDIR.pth',
        'filename': '4xLSDIR.pth',
        'subdir': 'upscale_models'
    },
    '4x_ultrasharp': {
        'url': 'https://huggingface.co/uwg/upscaler/resolve/main/ESRGAN/4x-UltraSharp.pth',
        'filename': '4x-UltraSharp.pth',
        'subdir': 'upscale_models'
    },
    '4x_nmkd_siax': {
        'url': 'https://huggingface.co/uwg/upscaler/resolve/main/ESRGAN/4x_NMKD-Siax_200k.pth',
        'filename': '4x_NMKD-Siax_200k.pth',
        'subdir': 'upscale_models'
    },
    '4x_remacri': {
        'url': 'https://huggingface.co/uwg/upscaler/resolve/main/ESRGAN/4x_foolhardy_Remacri.pth',
        'filename': '4x_foolhardy_Remacri.pth',
        'subdir': 'upscale_models'
    },
    '4x_nomos8k': {
        'url': 'https://huggingface.co/uwg/upscaler/resolve/main/ESRGAN/4xNomos8kDAT.pth',
        'filename': '4xNomos8kDAT.pth',
        'subdir': 'upscale_models'
    },
}

CLARITY_BUNDLES = {
    # Complete clarity stack: 2 checkpoints + ControlNet Tile + 5 ESRGAN upscalers (~5.3GB total)
    # realistic_vision_v5 = identity-preserving default; dreamshaper_8 = creative enhancement
    'clarity_bundle': [
        'realistic_vision_v5', 'dreamshaper_8', 'controlnet_tile_sd15',
        '4x_lsdir', '4x_ultrasharp', '4x_nmkd_siax', '4x_remacri', '4x_nomos8k'
    ],
    # Individual component bundles
    'clarity_checkpoints': ['realistic_vision_v5', 'dreamshaper_8'],
    'clarity_esrgan': ['4x_lsdir', '4x_ultrasharp', '4x_nmkd_siax', '4x_remacri', '4x_nomos8k'],
}


def normalize_key(model_input: str) -> str:
    """Expand bundle keys to comma-separated model key lists."""
    if model_input in CLARITY_BUNDLES:
        return ','.join(CLARITY_BUNDLES[model_input])
    if model_input in CLARITY_MODELS:
        return model_input
    return model_input


def parse_generic_repo(model_input: str) -> Optional[Dict[str, str]]:
    """Parse generic HuggingFace repo format: repo:filename:subdir[:branch]"""
    parts: List[str] = model_input.split(':')
    if len(parts) < 3:
        return None

    repo: str = parts[0]
    filename: str = parts[1]
    subdir: str = parts[2]
    branch: str = parts[3] if len(parts) > 3 else 'main'
    url: str = f"https://huggingface.co/{repo}/resolve/{branch}/{filename}"

    return {'url': url, 'filename': filename, 'subdir': subdir}


def download_model(model_key: str, base_output_dir: Path, token: str = "", force: bool = False) -> bool:
    """Download a clarity model — supports both predefined models and generic HF repos."""

    model_info: Optional[Dict[str, str]] = None

    if model_key in CLARITY_MODELS:
        model_info = CLARITY_MODELS[model_key]
        log('info', f'Downloading predefined model: {model_key}')
    elif ':' in model_key:
        model_info = parse_generic_repo(model_key)
        if model_info:
            log('info', f'Downloading generic HuggingFace model: {model_key}')
        else:
            log('error', f'Invalid generic repo format: {model_key}. Use: repo:filename:subdir[:branch]')
            return False
    else:
        log('error', f'Unknown model: {model_key}. Available: {", ".join(list(CLARITY_MODELS.keys()) + list(CLARITY_BUNDLES.keys()))}')
        return False

    url = model_info['url']
    filename = model_info['filename']
    subdir = model_info['subdir']
    target_dir = base_output_dir / subdir

    log('info', f'Target directory: {subdir}/')
    return download_with_aria2(url, target_dir, filename, token, force=force)


def main() -> int:
    all_keys = list(CLARITY_MODELS.keys()) + list(CLARITY_BUNDLES.keys())
    parser = argparse.ArgumentParser(description='HuggingFace downloader for Clarity Upscaler')
    parser.add_argument('--repos', required=True,
                        help=f'Comma-separated model keys. Available: {", ".join(all_keys)}. '
                             'Generic format: repo:filename:subdir[:branch]')
    parser.add_argument('--token', default='', help='HuggingFace API token')
    parser.add_argument('--output-dir', default='/workspace/ComfyUI/models',
                        help='Base ComfyUI models directory')

    args = parser.parse_args()

    token = args.token or os.getenv('HF_TOKEN', '')

    if not token:
        log('warning', 'No HuggingFace token provided - downloads may fail for gated models')

    force_sync = os.getenv('FORCE_MODEL_SYNC', 'false').lower() == 'true'
    if force_sync:
        log('info', 'FORCE_MODEL_SYNC=true - will re-download existing files')

    output_dir = Path(args.output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)

    valid_model_inputs = validate_models_list(args.repos, validate_huggingface_repo, 'HuggingFace')

    if not valid_model_inputs:
        log('error', 'No valid model inputs provided after validation')
        return 1

    all_model_keys: List[str] = []
    for model_input in valid_model_inputs:
        normalized = normalize_key(model_input)
        if ',' in normalized:
            all_model_keys.extend([k.strip() for k in normalized.split(',')])
        else:
            all_model_keys.append(normalized)

    # Deduplicate while preserving order
    seen = set()
    unique_keys = []
    for k in all_model_keys:
        if k not in seen:
            seen.add(k)
            unique_keys.append(k)
    all_model_keys = unique_keys

    log('info', f'Starting download of {len(all_model_keys)} models to {output_dir}')
    log('info', f'Model keys: {", ".join(all_model_keys)}')

    success_count = 0
    for model_key in all_model_keys:
        if download_model(model_key, output_dir, token, force=force_sync):
            success_count += 1
        else:
            log('warning', f'Failed to download model {model_key}')

    log('info', f'Downloaded {success_count}/{len(all_model_keys)} models successfully')
    return 0 if success_count > 0 else 1


if __name__ == "__main__":
    sys.exit(main())
