#!/bin/bash
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
COMFY_ROOT="$(dirname "$SCRIPT_DIR")"

"$SCRIPT_DIR/scripts/install-aria-ffmpeg.sh" || exit 1
source "$SCRIPT_DIR/scripts/common.sh"

# Diffusion model
cd "$COMFY_ROOT/models/diffusion_models/"
download_file "relayvsr_x2_lightx2v_int8_convrot.safetensors" "https://huggingface.co/Comfy-Org/RelayVSR/resolve/main/diffusion_models/relayvsr_x2_lightx2v_int8_convrot.safetensors"

# Flash decoder
cd "$COMFY_ROOT/models/vae/"
download_file "relayvsr_flash_vae_x2_fp32.safetensors" "https://huggingface.co/Comfy-Org/RelayVSR/resolve/main/vae/relayvsr_flash_vae_x2_fp32.safetensors"

echo -e "${GREEN}All downloads completed successfully.${NC}"
exit 0
