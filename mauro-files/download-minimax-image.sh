#!/bin/bash
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
COMFY_ROOT="$(dirname "$SCRIPT_DIR")"

"$SCRIPT_DIR/scripts/install-aria-ffmpeg.sh" || exit 1
source "$SCRIPT_DIR/scripts/common.sh"

HF_REPO="https://huggingface.co/Comfy-Org/MiniMax-H3-Image/resolve/main"

# VAE
cd "$COMFY_ROOT/models/vae/"
download_file "minimax_h3_image_vae_fp16.safetensors" "$HF_REPO/vae/minimax_h3_image_vae_fp16.safetensors"

# Diffusion Model
cd "$COMFY_ROOT/models/diffusion_models/"
download_file "minimax_h3_image_pruned_int8_convrot.safetensors" "$HF_REPO/diffusion_models/minimax_h3_image_pruned_int8_convrot.safetensors"

# Text Encoder (shared with the MiniMax H3 video workflows)
cd "$COMFY_ROOT/models/text_encoders/"
download_file "qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors" "$HF_REPO/text_encoders/qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors"

# Prompt Expander
download_file "qwen3.5_9b_w4a8_gptq.safetensors" "$HF_REPO/text_encoders/qwen3.5_9b_w4a8_gptq.safetensors"

echo -e "${GREEN}All downloads completed successfully.${NC}"
exit 0
