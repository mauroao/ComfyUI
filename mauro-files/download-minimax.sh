#!/bin/bash
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
COMFY_ROOT="$(dirname "$SCRIPT_DIR")"

"$SCRIPT_DIR/scripts/install-aria-ffmpeg.sh" || exit 1
source "$SCRIPT_DIR/scripts/common.sh"

# VAE
cd "$COMFY_ROOT/models/vae/"
download_file "minimax_h3_video_vae_fp16.safetensors" "https://huggingface.co/Comfy-Org/MiniMax-H3/resolve/main/vae/minimax_h3_video_vae_fp16.safetensors"
download_file "minimax_h3_audio_vae_fp32.safetensors" "https://huggingface.co/Comfy-Org/MiniMax-H3/resolve/main/vae/minimax_h3_audio_vae_fp32.safetensors"

# Diffusion Models
cd "$COMFY_ROOT/models/diffusion_models/"
download_file "minimax_h3_fl2va_pruned_int8_convrot.safetensors" "https://huggingface.co/Comfy-Org/MiniMax-H3/resolve/main/diffusion_models/minimax_h3_fl2va_pruned_int8_convrot.safetensors"
download_file "minimax_h3_ref2va_pruned_int8_convrot.safetensors" "https://huggingface.co/Comfy-Org/MiniMax-H3/resolve/main/diffusion_models/minimax_h3_ref2va_pruned_int8_convrot.safetensors"

# Text Encoders
cd "$COMFY_ROOT/models/text_encoders/"
download_file "qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors" "https://huggingface.co/Comfy-Org/MiniMax-H3/resolve/main/text_encoders/qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors"

# Turbo LoRA (larryvrh v4-600 EMA, drbaph's pruned-checkpoint conversion) - for video/minimax_h3_i2v_wsl_turbo.json
cd "$COMFY_ROOT/models/loras/"
download_file "minimax_h3_turbo_v4_step600_ema_pruned_comfyui.safetensors" "https://huggingface.co/drbaph/MiniMax-H3-Turbo-Lora-ComfyUI/resolve/main/minimax_h3_turbo_v4_step600_ema_pruned_comfyui.safetensors"

# Official ref2v Turbo LoRA (4 steps) - for video/minimax_h3_ref2va_wsl.json
download_file "minimax_h3_ref2v_turbo_4step_v0.1_comfyui_bf16.safetensors" "https://huggingface.co/Comfy-Org/MiniMax-H3/resolve/main/loras/minimax_h3_ref2v_turbo_4step_v0.1_comfyui_bf16.safetensors"

# Bounce LoRA (Civitai) - for video/minimax_h3_i2v_wsl_turbo.json
download_file_v2 "minimax-lora-bounceV07-000230_Intense.safetensors" "https://civitai.red/api/download/models/3242184?fileId=3124773&token=${RP_TOKEN}"
download_file_v2 "minimax-lora-bounceV07_fl2va-000230_Intense.safetensors" "https://civitai.red/api/download/models/3258590?fileId=3141848&token=${RP_TOKEN}"
download_file_v2 "minimax-lora-titfuck_sideview-h3-7030.safetensors" "https://civitai.red/api/download/models/3289602?fileId=3174021&token=${RP_TOKEN}"
download_file_v2 "minimax-lora-H3_slop_bounce.safetensors" "https://civitai.red/api/download/models/3250381?fileId=3137071&token=${RP_TOKEN}"

# Private HuggingFace LoRAs (require HF_TOKEN) - for video/minimax_h3_i2v_wsl_character_lora.json and video/minimax_h3_ref2va_wsl*.json
download_file_hf_private "s3xyv3n3r4_h3_i2v_v2_000001500.safetensors" "https://huggingface.co/mauroao/lora_minimax_h3_i2v_s3xyv3n3r4/resolve/main/training_result_1/checkpoint_6/s3xyv3n3r4_h3_i2v_v2_000001500.safetensors"
download_file_hf_private "s3xyv3n3r4_h3_i2v_v2_000001750.safetensors" "https://huggingface.co/mauroao/lora_minimax_h3_i2v_s3xyv3n3r4/resolve/main/training_result_1/checkpoint_7/s3xyv3n3r4_h3_i2v_v2_000001750.safetensors"

# Upscale Model
cd "$COMFY_ROOT/models/upscale_models/"
download_file "RealESRGAN_x2.pth" "https://huggingface.co/ai-forever/Real-ESRGAN/resolve/a86fc6182b4650b4459cb1ddcb0a0d1ec86bf3b0/RealESRGAN_x2.pth?download=true"

echo -e "${GREEN}All downloads completed successfully.${NC}"
exit 0
