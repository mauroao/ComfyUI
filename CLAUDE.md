# CLAUDE.md

This is Mauro's fork of ComfyUI (`origin` = `mauroao/ComfyUI`), tracking `upstream` = `comfyanonymous/ComfyUI`. He runs it in three environments — WSL2/RTX 4060, MacBook M1, and a RunPod Docker image — each with its own setup under `mauro-files/`.

Last merged with `upstream/master` on 2026-11-10 (pulled in `MiniMaxH3AddGuide`, needed by `video/minimax_h3_ref2va_wsl.json`). The only merge conflict was `main.py`'s timing log, which kept the fork's version (see below).

To re-check what's custom vs. stock at any time:
```
git diff $(git merge-base HEAD upstream/master) HEAD --stat
```

## What's custom (Mauro's) vs. stock ComfyUI

Everything is stock ComfyUI **except**:

- **`mauro-files/`** — entirely custom (see below).
- **`.dockerignore`** — new, for the RunPod image build.
- **`.gitignore`** — changed to track `user/default/workflows/` and `user/default/comfy.settings.json` instead of ignoring all of `/user/`.
- **`user/default/comfy.settings.json`** and **`user/default/workflows/{image,video}/*.json`** — his personal UI settings and saved workflows, organized into `image/`/`video/` subfolders.
- **`main.py`** — one intentional simplification: execution time is always logged as `HH:MM:SS`, not switched to seconds under 10 minutes like upstream. This is deliberate — don't "fix" it back to match upstream.
- **`input/example.png`** removed, **`output/_output_images_will_be_put_here`** added (empty placeholder).
- **`custom_nodes/*`** — installed locally via `mauro-files/install-custom-nodes.sh`, but **not git-tracked** (gitignored). Don't expect `git diff`/`git status` to show anything there.

Everything else (`comfy/`, `comfy_api/`, `comfy_execution/`, `comfy_extras/`, `api_server/`, `app/`, `server.py`, `execution.py`, `nodes.py`, `folder_paths.py`, `README.md`, etc.) is unmodified upstream ComfyUI.

**`AGENTS.md`** (repo root) is 100% upstream and already defines the engineering rules for touching core ComfyUI code (small diffs, no telemetry/internet requests, architecture-boundary rules). Follow it whenever changing anything outside `mauro-files/` — it isn't repeated here.

## The three execution environments

### 1. WSL2 + RTX 4060 (main dev / heaviest local generation)
- `.venv`-based: create it with `mauro-files/local-only/create_venv.sh` (run via `source` to keep it active). CUDA 13.0 toolkit via `mauro-files/local-only/install-cuda-toolkit.sh`, PyTorch 2.11.0 cu130 wheels via `mauro-files/local-only/install-pytorch`, SageAttention 2.2.0 built from source via `mauro-files/install-sageattention.sh`.
- Migrated from cu128 to cu130 on 2026-12-22. `comfy/quant_ops.py` disables comfy-kitchen's CUDA backend (the fast int8/fp8/NVFP4 kernels) when PyTorch is built for CUDA older than 13. Benchmark on the 4060 Ti, MiniMax H3 fl2va int8, 864x480, 56 frames: ~13.4 s/step on cu128, ~3.8 s/step on cu130. Timings elsewhere in this file from before that date were measured on cu128. SageAttention must be built with an `nvcc` whose major version matches PyTorch's CUDA; the install script checks this. The NVIDIA driver lives only on Windows, never install one inside WSL.
- `mauro-files/run*.sh` launchers share one skeleton, `mauro-files/scripts/run-common.sh` (env detection via `WSL_DISTRO_NAME`/`uname`, `.venv` check, Triton pre-warm, the final per-environment `python main.py` invocation). Each `run-*.sh` is a thin wrapper: it sets an `EXTRA_ARGS` bash array (plus any extra env vars) and sources the common script — never edit the detection/pre-warm logic in more than one place again, it only lives in `run-common.sh` now.
  - `mauro-files/run.sh` — baseline, `EXTRA_ARGS=()`. Runs `python main.py --disable-pinned-memory --use-sage-attention` on WSL (see per-environment variants below).
  - `mauro-files/run-minimax.sh` — adds `--reserve-vram 2`, for `video/minimax_h3_i2v_wsl.json` on the 16GB card (renamed from `run-reserve-vram.sh`).
- `mauro-files/check.sh` is the dependency doctor: checks Python/torch/triton/sageattention/CUDA versions and prints a pass/fail table.

### 2. MacBook M1 (image-generation focus)
- `.venv`-based (same `create_venv.sh` as above). PyTorch nightly wheels via `mauro-files/local-only/install-pytorch-mac` (the `nightly/cpu` index is the correct way to get MPS-enabled torch on Apple Silicon — there's no separate "mps" wheel variant).
- Launch with the same `mauro-files/run.sh` — Darwin branch runs `python main.py --listen` (no SageAttention, it's CUDA-only).

### 3. RunPod Docker image (heavy video generation, higher resolutions)
- Built/pushed via `mauro-files/Makefile` (`make -C mauro-files docker-build` / `docker-push`, image tag `mauroao/runpod-comfy:0.1.16`) and `mauro-files/Dockerfile`. Bump `TAG` before every rebuild, so `docker-push` doesn't silently overwrite a published image.
- **CUDA 13.0 since `0.1.16`** (built on 2026-12-22, 22.5GB, tested locally on the 4060 Ti but not on RunPod: fast kernels active, all 19 custom nodes load, SageAttention builds and runs; no full generation was run in the container). `0.1.15` (2026-08-07) and older are on CUDA 12.8, without the fast comfy-kitchen kernels (see the WSL section).
  - Base `runpod/base:3.1.1-cuda1300-ubuntu2404` (CUDA 13.0 toolkit, no PyTorch), plus the same PyTorch 2.11.0 cu130 wheels as WSL. Keep the pins in `Dockerfile` and `local-only/install-pytorch` equal. There is no `runpod/pytorch` tag with torch 2.11, and that image is just `runpod/base` plus PyTorch, so starting from the base avoids shipping PyTorch twice.
  - Avoid `runpod/pytorch:*-cu1300-torch280-*`: `cu1300` there is only the toolkit, its PyTorch is a cu129 wheel, so the fast kernels stay disabled. The last `Dockerfile` step fails the build if PyTorch isn't cu130.
  - The host needs an NVIDIA driver of the 580 branch or newer. When deploying, select every CUDA version from 13.0 up, not only 13.0: the RunPod filter reportedly matches exact versions, and hosts with newer drivers (13.1, 13.2) run this image too. On an older host the container fails to start with `unsatisfied condition: cuda>=13.0`.
- No venv — system Python inside the container. Image build runs `install-custom-nodes.sh` + `install-pip-requirements.sh`. SageAttention isn't in the image: run `install-sageattention.sh` inside the pod, since `run.sh` always passes `--use-sage-attention`.
- Same `run.sh` "else" branch: sets `AIOHTTP_NO_SENDFILE=1`, runs `python main.py --listen --use-sage-attention`.
- Models are pulled at container runtime via the `download-*.sh` scripts, not baked into the image.
- `.dockerignore` must exclude every folder with personal files or models, because `COPY . .` takes the rest and the Docker Hub repository is public. `0.1.14` and `0.1.15` shipped the images from `input/`; it's excluded since `0.1.16`.

## Model download scripts (`mauro-files/download-*.sh`)

All share helpers from `mauro-files/scripts/common.sh`: `download_file` (aria2c), `download_file_v2` (wget, for Civitai), `download_file_hf_private` (wget + Bearer token, for private HF repos) — all skip downloads that already exist on disk. They also run `scripts/install-aria-ffmpeg.sh` first to make sure `aria2c`/`ffmpeg` are present.

Env vars required: `RP_TOKEN` (Civitai API token) for anything from civitai.com/civitai.red; `HF_TOKEN` (HuggingFace token) only for the private-HF calls.

- `download-sdxl.sh` — SDXL checkpoint + LoRAs for the `sdxl*` workflows.
- `download-face-correction.sh` — face bbox detector for Impact-Pack's FaceDetailer, used by `sdxl_face_correction` workflow; depends on the SDXL checkpoint above.
- `download-wan21.sh` — WAN 2.1 base models + LoRAs for the `wan-2.1-*` workflows.
- `download-wan22.sh` — WAN 2.2 base models + LoRAs (incl. SVI v2 PRO) for the `wan-2.2-*` workflows.
- `download-minimax.sh` — MiniMax H3 VAE/diffusion/text-encoder models for `video_minimax_h3_i2v`, plus the larryvrh v4-600 EMA Turbo LoRA (drbaph's pruned-checkpoint conversion) for `video/minimax_h3_i2v_wsl_turbo.json`. It also downloads the `ref2va` checkpoint (`minimax_h3_ref2va_pruned_int8_convrot`, ~21GB) and the official `minimax_h3_ref2v_turbo_4step_v0.1` LoRA for `video/minimax_h3_ref2va_wsl.json`.
- `download-minimax-image.sh` — MiniMax-H3-Image int8 diffusion model + image VAE + Qwen3.5 9B prompt expander, for `image/minimax_h3_image_edit_wsl.json`. The NVFP4 text encoder is the same file the H3 video workflows use.
- `download-relayvsr.sh` — RelayVSR 2x model + Flash decoder (~5.3GB) for `video/video_upscale_relayvsr_2x.json`.
- `download-ace-step.sh` — ACE-Step 1.5 Turbo all-in-one checkpoint (model + text encoder + VAE in one file), for `audio/ace_step_1_5_m2m_retake.json`.

## RunPod machine for image `0.1.16`

Settings to pick when deploying `mauroao/runpod-comfy:0.1.16` (CUDA 13.0). Prices and specs come from RunPod's API on 2026-12-22; prices, stock and the RAM per machine change, so check them before deploying.

| Setting | Value |
|---|---|
| GPU vendor | NVIDIA only. The MI300X/MI350 are AMD and don't work |
| GPU generation | PyTorch cu130 supports Turing (RTX 20xx) or newer, so no V100. Prefer Ada, Hopper or Blackwell for the fp8 models |
| VRAM | 24GB minimum, 32GB+ recommended, 96GB for high resolutions or long clips |
| System RAM | 64GB recommended. H3 loads ~37GB of model files (diffusion model + text encoder) and offloads to RAM what doesn't fit in VRAM. The 4060 Ti machine has 62GB |
| CUDA filter | 13.0 and every newer version (driver 580+) |
| Container disk | 100GB for `download-minimax.sh` (~67GB), 130GB if also running `download-minimax-image.sh` (+~30GB). Models go to `/ComfyUI/models`, on the container disk, not on the `/workspace` volume, so they are lost when the pod stops |
| HTTP port | 8188 (ComfyUI). Add 8888 for Jupyter, which also needs `JUPYTER_PASSWORD` |
| Env vars | `RP_TOKEN` (Civitai) for the download scripts |
| Region | Not the EU, UK, South Korea or US when using MiniMax-H3-Image (license) |

| GPU | VRAM | Generation | Secure $/h | Use |
|---|---|---|---|---|
| RTX 4090 | 24GB | Ada | 0.89 | WAN 2.1/2.2, SDXL. Check the RAM, some machines have only 41GB |
| RTX PRO 4500 Blackwell | 32GB | Blackwell | 0.72 | Cheapest 32GB with native NVFP4, slower chip than the 5090 |
| **RTX 5090** | 32GB | Blackwell | 1.39 | **Default choice** for H3 and WAN |
| L40S / RTX 6000 Ada | 48GB | Ada | 1.09 | More VRAM for long WAN clips, no native NVFP4 |
| **RTX PRO 6000 Blackwell** | 96GB | Blackwell | 2.69 | H3 at high resolution or long duration, everything stays in VRAM |
| H100 / H200 | 80-141GB | Hopper | 2.89-5.29 | Works, no native NVFP4 |
| B200 / B300 | 180-288GB | Blackwell | 8.99-9.29 | Only when speed matters more than cost |

Avoid Ampere (A40, A5000, A6000, A100, RTX 30xx): no native fp8. These picks are based on specs, not on benchmarks run on RunPod. SageAttention was only tested on the 4060 Ti (Ada), so on Blackwell check that `install-sageattention.sh` passes its functional test.

First steps in the pod:
```
cd /ComfyUI
./mauro-files/install-sageattention.sh
./mauro-files/check.sh
./mauro-files/download-minimax.sh
./mauro-files/run.sh
```
The startup log must show `Found comfy_kitchen backend cuda: {'available': True, 'disabled': False`.

## RunPod GPU recommendations per video workflow

Model formats differ across the tracked video workflows, which changes which RunPod GPU class makes sense. General rule: fp8 needs Ada Lovelace or newer (RTX 40xx/L40S/RTX 50xx/H100/B-series all qualify — Ampere/A100 has no native fp8 tensor cores and will fall back to a slower path); NVFP4 specifically only gets native tensor-core acceleration on Blackwell (RTX 50xx, RTX PRO 6000 Blackwell, B200/B300 — compute capability sm_120). On older architectures NVFP4 still works (comfy-kitchen/`comfy/quant_ops.py` has a software stochastic-rounding fallback) but slower, with the same VRAM footprint.

- **`wan-2.1-T2V-768.json`, `wan-2.1-T2V-768-v2.json`, `wan-2.1-I2V-768.json`** — single 14B diffusion model in `fp8_e4m3fn` + UMT5-XXL fp8 text encoder. Fits comfortably on a 24GB card. Recommended: **RTX 4090 (24GB)**; RTX 5090 (32GB) if it's cheap/available for extra headroom with LoRAs stacked.
- **`wan-2.2-I2V-768-fp8.json`, `wan-2.2-FLF2V-768-fp8.json`** — WAN 2.2 MoE-style dual model (separate high-noise/low-noise 14B `fp8_scaled` checkpoints, swapped sequentially, not both resident at once) + same text encoder/VAE. Similar peak VRAM to 2.1 but more headroom is safer given the extra LoRA (lightx2v 4-step). Recommended: **RTX 4090 (24GB)** minimum, **RTX 5090 (32GB)** preferred.
- **`wan-2.2-SVI-v2.json`** — same dual-model base plus the Stable Video Infinity v2 PRO LoRAs for long-form/extended video generation, which keeps more frame context resident and raises peak VRAM meaningfully above the plain I2V workflow. Recommended: **RTX 5090 (32GB)**, or **L40S (48GB)** for longer clips/higher batch.
- **`video/minimax_h3_i2v_runpod.json`** (the WSL-local counterpart, `minimax_h3_i2v_wsl.json`, isn't a RunPod concern — see the tracked-workflows section above) — needs image `0.1.14` or newer (the H3 nodes landed upstream after `0.1.13`), and `0.1.16` or newer for the fast int8/NVFP4 kernels. By far the heaviest workflow otherwise: `int8_convrot` diffusion model + a **32B-parameter Qwen3VL text encoder quantized to NVFP4** (`qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors`) + separate video/audio VAEs. The 32B NVFP4 text encoder alone is ~16GB+ of weights before activations, VAEs, and the diffusion model are even loaded. A Blackwell GPU gives native NVFP4 throughput. Recommended: **RTX 5090 (32GB)** as the default, since dynamic VRAM offload already runs these models on the 16GB 4060 Ti; **RTX PRO 6000 Blackwell (96GB)** for high resolutions or long clips; **B200/B300** if throughput matters more than cost.
- **`sdxl.json`, `sdxl_face_correction.json`** — not video, but for reference: SDXL + Impact-Pack FaceDetailer is light by comparison, any 16GB+ Ada/Ampere card is fine.

**Why this matters for the fork specifically**: all `mauro-files/run*.sh` launchers always pass `--use-sage-attention` (baked into `run-common.sh`), and SageAttention 2.2.0 (built via `mauro-files/install-sageattention.sh`) targets CUDA/Ada-class kernels — if a future workflow ever gets tested on non-Ada architectures on RunPod (e.g. an A100), confirm SageAttention still builds/runs there before assuming the same launch flags apply.

## Custom nodes

Installed via `mauro-files/install-custom-nodes.sh` (clones into `custom_nodes/`, which is gitignored — never expect these to show up in `git status`): comfyui-manager, comfyui-frame-interpolation, comfyui-videohelpersuite, comfyui-wanvideowrapper, comfyui-kjnodes, comfyui-mediamixer, ComfyUI-GGUF, ComfyUI-TeaCache, ComfyUI-Easy-Use, rgthree-comfy, comfyui-impact-pack, comfyui-impact-subpack, comfyui-sol-attn, ComfyUI-SeedVR2_VideoUpscaler, ComfyUI-MiniMax-H3-Turbo, comfyui_controlnet_aux, ComfyUI-OpenPose-Studio, ComfyUI-JoyCaption.

`ComfyUI-JoyCaption` (1038lab) runs JoyCaption Beta One, an uncensored VLM built for LoRA dataset captions, for `utils/joycaption_dataset_captions.json`. Its `requirements.txt` (adds `bitsandbytes` and `compressed-tensors`) is installed by `install-pip-requirements.sh`. Upstream `JC.py` breaks on transformers 5 in two ways. It crashes with `'SizeDict' object cannot be interpreted as an integer`. Its bare `llm_int8_skip_modules` names (`vision_tower`, …) no longer match transformers 5's full module paths, so the vision tower gets quantized too. The install script symlinks the patched copy from `mauro-files/files/ComfyUI-JoyCaption/JC.py` over it, same pattern as the TeaCache fix. Models auto-download from HF into `models/LLM/<repo name>` on first use, so there's no `download-*.sh` entry.

`comfyui_controlnet_aux` (Fannovel16) supplies `DWPreprocessor` and `ComfyUI-OpenPose-Studio` (andreszs) supplies the `OpenPoseStudio` editor/renderer node, both used by `pose_from_text.json`. Their pip requirements are installed by `install-pip-requirements.sh` (OpenPose Studio has none of its own).

`ComfyUI-MiniMax-H3-Turbo` (Larryvrh) supplies the `MiniMaxH3TurboLoRA` and `MiniMaxH3TurboSampler` nodes used by `video/minimax_h3_i2v_wsl_turbo.json` (see below) — pure Python, no extra pip deps (`dependencies = []` in its `pyproject.toml`), so nothing beyond the git clone is needed in `.venv`.

The script also symlinks `mauro-files/files/nodes.py` over ComfyUI-TeaCache's own `nodes.py` — a fix for a [known upstream TeaCache issue](https://github.com/welltop-cn/ComfyUI-TeaCache/issues/178).

`custom_nodes/comfyui-wan-frame-length` isn't cloned from anywhere — it's a hand-written local node (a single INT primitive constrained to `step=4`, for WAN's 4n+1 frame-count rule) with no upstream repo. Its source lives in `mauro-files/files/comfyui-wan-frame-length/__init__.py` and the install script symlinks it into `custom_nodes/`, same pattern as the TeaCache fix above.

`custom_nodes/comfyui-rife-stream-save` is another hand-written local node, symlinked the same way from `mauro-files/files/comfyui-rife-stream-save/__init__.py`. `RifeInterpolateSaveVideo` calls comfyui-frame-interpolation's `RIFE VFI` in chunks of 32 frame pairs and encodes each chunk straight to MP4. The stock RIFE → Create Video → Save Video chain keeps every interpolated frame in RAM as float32, and a 1664-frame 2x upscale got ComfyUI killed by the Linux OOM killer on 2026-12-22. The chunked output is bit-identical to running RIFE in one pass. With it, 1664 frames peak at ~46GB. Clear the execution cache before re-running a long clip with changed settings: the previous upscale stays in RAM during the new run (61GB+). RunPod images up to `0.1.16` don't have this node.

`ComfyUI-SeedVR2_VideoUpscaler` also needs its own `requirements.txt` installed — `mauro-files/install-pip-requirements.sh` has a line for it alongside the other per-node requirement installs.

## Tracked personal workflows (`user/default/workflows/`)

Tracked in git deliberately (see `.gitignore` change above), organized into subfolders by media type:

- `image/`: `sdxl.json`, `sdxl_face_correction.json`, `pose_from_text.json`, `minimax_h3_image_edit_wsl.json`
- `video/`: `minimax_h3_i2v_runpod.json`, `minimax_h3_i2v_wsl.json`, `minimax_h3_i2v_wsl_turbo.json`, `minimax_h3_flf_wsl_turbo.json`, `minimax_h3_ref2va_wsl.json`, `minimax_h3_ref2va_wsl_extend.json`, `minimax_h3_i2v_wsl_character_lora.json`, `wan-2.1-T2V-768.json`, `wan-2.1-T2V-768-v2.json`, `wan-2.1-I2V-768.json`, `wan-2.2-I2V-768-fp8.json`, `wan-2.2-FLF2V-768-fp8.json`, `wan-2.2-SVI-v2.json`, `video_upscale_1080p.json`, `video_upscale_relayvsr_2x.json`
- `audio/`: `ace_step_1_5_m2m_retake.json`
- `utils/`: `joycaption_dataset_captions.json`

`minimax_h3_i2v_runpod.json` is the stock MiniMax H3 workflow (int8 diffusion model + NVFP4 text encoder, no acceleration nodes) for the RunPod GPU. `minimax_h3_i2v_wsl.json` is a variant tuned for the WSL2/RTX 4060 Ti's 16GB VRAM: `ComfyUI-sol-attn`'s `MiniMaxH3ChunkFeedForward` node chunks the MLP forward to cap peak activation memory (currently `chunks=4`), letting the same int8/NVFP4 model run at higher resolutions than it otherwise could on 16GB. `user/default/comfy.settings.json` is his personal UI settings, also tracked.

`minimax_h3_i2v_wsl_turbo.json` is `minimax_h3_i2v_wsl.json` plus the larryvrh v4-600 EMA Turbo LoRA (via `ComfyUI-MiniMax-H3-Turbo`'s `MiniMaxH3TurboLoRA`/`MiniMaxH3TurboSampler` nodes, inserted after the existing `MiniMaxH3ChunkFeedForward`), steps dropped 16→8. Chosen after comparing the available MiniMax H3 acceleration LoRAs (larryvrh, lightx2v/ModelTC, joyfox) against an independent quantitative benchmark ([jo-nike/h3-turbo-eval](https://jo-nike.github.io/h3-turbo-eval/)): larryvrh's EMA LoRA at 8 steps tracked the 20-step baseline closely (~0.95× normalized detail, same "take" when combined with SageAttention), while lightx2v v0.1 measurably lost fine detail and was jitterier on low-motion shots — exactly the slow/static-camera style of these prompts. Confirmed working by Mauro on 2026-08-12 — good quality, meaningfully faster than the 16-step baseline. `low_vram` is left off (bypass mode, sharper) on the LoRA node; switch it on if a shot OOMs.

`minimax_h3_flf_wsl_turbo.json` is the first+last-frame (FL2VA) counterpart of `minimax_h3_i2v_wsl_turbo.json`: same graph, plus a second `LoadImage` wired into the subgraph's `last_frame` input. No new model is needed — the checkpoint is already the `fl2va` one and `MiniMaxH3ImageToVideo` pins `last_frame` to the final frame index. The prompt's first line is the official FL2VA alignment line (from MiniMax-AI/MiniMax-H3's `h3-prompt-writing` guide) instead of the I2VA one; its `S.SS` timecode is hardcoded to `14.38` (14s duration → 345 frames snapped to the 17k+5 grid → 345/24) and must be edited by hand whenever the duration primitive changes. The first frame is stretched to the canvas but the last frame is center-cropped, so both images should share the canvas aspect ratio. Untested caveat: the larryvrh Turbo LoRA was benchmarked on I2V only; if the ending snaps or loses quality, compare against the non-turbo 16-step workflow, or try lightx2v's FL2V-specific Turbo LoRA v1.0. Good last frames can be made with `minimax_h3_image_edit_wsl.json` starting from the first frame.

`minimax_h3_ref2va_wsl.json` targets the **character drift** of `minimax_h3_i2v_wsl_turbo.json`, where a very specific face/body slowly turns generic over the clip. In i2va the identity only comes from the frame-0 keyframe. ref2va (separate `minimax_h3_ref2va_pruned_int8_convrot` checkpoint, same size as fl2va) keeps up to 9 reference images in context at every step and frame instead. The workflow is built from the official `video_minimax_h3_multiframe_reference` template (flat graph, no generation subgraph):
- The start image is `ref_image_0` (`<Picture 1>`) **and** goes through `MiniMaxH3AddGuide` at `frame_idx=0` to lock the exact first frame. The official template uses no guide at 0s and relies on the prompt alone, so bypass that node to go back to that behaviour.
- Three more `LoadImage` nodes feed `<Picture 2..4>` as identity photos (face close-up, full body, another angle). The node grows more slots, up to 9. They default to the start image as a placeholder, so swap in real photos.
- The prompt uses the official ref2va sections (`subject_definitions`, `summary`, `retention_analysis` with `fully_preserved`, `detailed_description`, `overall_soundscape`, `non_diegetic_music`). It defines `<Subject 1>` as `s3xyv3n3r4` and repeats the trigger in every section. It leaves out permanent traits (hair color, breast size), since the LoRA and the identity photos carry them. cfg 1, no negative.
- Model chain: `UNETLoader` → `MiniMaxH3ChunkFeedForward` (sol-attn, same as the i2v WSL workflows) → official switch "Enable ref2v Turbo LoRA". Off means 20 steps, the default, best identity. On means the official 4-step ref2v LoRA, which the docs say weakens reference adherence. The larryvrh LoRA isn't used, since it was trained on fl2va.
- Since 2026-12-20 it's the ref2va counterpart of `minimax_h3_i2v_wsl_character_lora.json`, to cut that workflow's late-frame drift. It uses the same start photo and scene, and the venera character LoRA (`s3xyv3n3r4_h3_i2v_v2_000001500`) is active at **1.1** after the switch. The canvas comes from `ImageScaleToTotalPixels` (0.4 MP, steps of 32) + `GetImageSize` on `<Picture 1>` instead of a fixed 3:4 `ResolutionSelector`. The LoRA was trained on fl2va, so how well it works on ref2va is unknown.
- Filename counter, raw `SaveVideo` and the bypassed Upscale group are copied from the turbo workflow. Launch with `run-minimax.sh`.
- Untested on the 4060 Ti as of 2026-11-10. If it OOMs, lower the duration first; `ref_image_size=max` is much slower.

`minimax_h3_ref2va_wsl_extend.json` (2026-12-21) extends an existing video with seamless motion instead of restarting from a single last frame. It is `minimax_h3_ref2va_wsl.json` with the start image replaced by a short clip:
- `LoadVideo` → `GetVideoComponents` loads the **last 22 frames** of the previous video (cut by hand into `input/`, first one: `input/v4_tail_22f.mp4`). `MiniMaxH3AddGuide` anchors them at `frame_idx=0`. This is the official continuation path from the `video_minimax_h3_multiframe_reference` template note. `ref_videos`/`<Video k>` is only a semantic reference, needs 2–15s and has no timeline position, so it doesn't work for this.
- Add Guide keeps the **first** 17k+5 frames (5, 22, 39…) of the batch, so the clip must have exactly that many frames and end on the previous video's last frame.
- The canvas comes from `GetImageSize` on the clip, so it always matches the previous video, with no 544×768 rounding. The math node computes `length = clip frames + new seconds * 24`, snapped to 17k+5: 10s gives 277 frames, 255 of them new.
- The three identity photos are now `<Picture 1..3>`, and the venera LoRA and 20 steps are unchanged. The prompt is a generic TikTok-dance placeholder that describes the given opening as already done.
- Two saves: `1raw` (all frames with audio, to check guide adherence) and `2continuation` (`ImageFromBatch` drops the guide frames, no audio). Join the previous video and `2continuation` with `video_joiner --transition none`, without `--drop-first-frame`.
- Optional color match, off by default: a `PrimitiveBoolean` drives a lazy `ComfySwitchNode` between the raw decode and KJNodes' `ColorMatch` (`mkl`, reference = last guide frame), feeding both saves. It fixes the gradual darkening/color drift of continuations (tested by hand on v5: luma 103→111, matching the previous video's 110). Leave it off when the camera moves or new elements enter, since it pulls every frame toward one frame's palette.
- Estimated ~95–115 s/step on the 4060 Ti (~33–40 min for +10.6s): about 20% more video tokens than the 10s ref2va. Untested as of 2026-12-21.

`minimax_h3_i2v_wsl_character_lora.json` is the quality-first i2va variant with Mauro's own character LoRA, currently `s3xyv3n3r4_h3_i2v_v2_000001750.safetensors` (second training run of 2026-11-12, step 1750, the last checkpoint; the run was planned for 2000 steps but stopped at 1750; the v1 run was deleted). ai-toolkit, rank 16, trigger `s3xyv3n3r4`, trained on the fl2va model; all 208 LoRA patches attach cleanly. It is built from the flat ref2va graph, not the turbo subgraph:
- `minimax_h3_fl2va_pruned_int8_convrot` → `MiniMaxH3ChunkFeedForward` → character LoRA at 1.2 (Mauro found anything above 1.2 degrades the image) → a bypassed optional motion/concept LoRA (~0.6) → `BasicGuider`. There is no turbo LoRA, because distilled turbo LoRAs dilute the character LoRA and the keyframe, and the late frames are where drift shows up.
- `res_multistep`/`simple`, 20 steps (the official default; 25 took ~31 min per 10s clip at ~74 s/step on the 4060 Ti), start image as `first_frame`. The canvas comes from `ImageScaleToTotalPixels` (0.4 MP, steps of 32) + `GetImageSize`, so it follows the photo's aspect ratio and frame 0 is never stretched.
- The prompt makes `s3xyv3n3r4` the subject of almost every sentence and leaves out permanent traits like hair color and breast size (the captions left them out too, so they live in the trigger). It asks for a static camera and the face visible the whole time, both to limit drift.
- No upscale or interpolation by design: Mauro does that later with `video_upscale_1080p.json`. Launch with `run-minimax.sh`. Untested as of 2026-11-12.
- Community NSFW checkpoints checked on 2026-11-12: H3 Eros Max (Civitai 2851079, turbo-merged fl2va/Omni hybrid, int8 ~20.5–22GB) and DaSiWa (Civitai 2877206, ref2va merge, int8 20.5GB / w6a8 16.4GB / w4a8 12.3GB). Both are the same size class as the stock int8 model, so they'd load the same way with dynamic VRAM offload. Neither is needed for NSFW: base H3 is already largely uncensored. Both are merges of other LoRAs, so the venera LoRA, trained on stock fl2va, may hold identity less well on them.

`minimax_h3_image_edit_wsl.json` (2026-12-22) edits images with MiniMax-H3-Image, a separate checkpoint from the H3 video models (needs ComfyUI 0.45.0+). It is the official `image_minimax_h3_image_edit` template with these changes: the NVFP4 text encoder instead of the 27GB int8 one, `lanczos` instead of `area` for the input upscale, optional bypassed Pictures 2 to 4, and the prompt expander off by default. 6 steps, CFG 1, no negative prompt. Launch with `run-minimax.sh`.
- Picture 1 defines the aspect ratio, and the output is 4 MP. The model works from about 4 to 20 MP and degrades below that. Prompts refer to inputs as `<Picture 1>`, `<Picture 2>`.
- Measured on the 4060 Ti (cu130, 4 MP): ~41s per edit with models loaded, ~72s for the first one, ~102s from a cold start with two pictures (~10 s/step instead of ~6.3). The prompt expander adds ~2.5 minutes.
- The license excludes the EU, UK, South Korea and US, which matters when picking a RunPod datacenter.

`pose_from_text.json` creates an OpenPose skeleton from text. It was made for the Qwen-Image-Edit pose workflow, removed on 2026-12-22 together with everything else for Qwen-Image-Edit in favor of MiniMax-H3-Image, so no tracked workflow uses its output now. SDXL (`juggernautXL_ragnarokBy`) renders 4 generic reference photos from a natural-language pose/framing prompt (896×1152, ≈ Picture 1's aspect). `ImageFromBatch` picks one, then `DWPreprocessor` (torchscript bbox + pose models, auto-downloaded) extracts the skeleton into `OpenPoseStudio` for manual touch-up. The edited pose is exported as JSON (`OPS_ShowString`) and as a PNG in `output/pose/`. Gotcha: while DWPose is linked into OpenPose Studio's `pose_keypoint`, it overrides the edited `pose_json` widget on every queue, so delete that link after editing.

`video_upscale_1080p.json` is a standalone SeedVR2 upscale + RIFE interpolation pipeline — takes an already-rendered raw video from `output/video/` and upscales it to ~1080p independent of the generation workflow that made it. Light compared to everything else here: DiT 3B fp8 (~3.2GB) + VAE (~0.5GB), both auto-download on first use (no `download-*.sh` entry needed). Tuned for the WSL2 16GB card (`blocks_to_swap=16`, `offload_device=cpu`, VAE tiling) but small enough it should also just work on the MacBook M1 — the `SeedVR2LoadDiTModel`/`SeedVR2LoadVAEModel` nodes have `cuda:0` hardcoded as the device widget though, which would need changing to `mps` there first. Full notes (flicker/ghosting mitigation, FlashVSR as an alternative): `mauro-files/docs/video-upscale-notes.md`.

`video_upscale_relayvsr_2x.json` (2026-12-22) is the alternative to the SeedVR2 workflow for videos where SeedVR2 exaggerates skin (wrinkles, blotches). RelayVSR X2 (native nodes, 1 step, CFG 1) + RIFE to 48fps through the local `RifeInterpolateSaveVideo` node, output exactly 2x. In tests on the 4060 Ti it amplified skin wrinkles about half as much as SeedVR2 and ran ~20x faster. `detail` in `VSRDecode` (default 0.7) sets the skin texture strength. Sharpness pulses slightly every 15 frames, lower `detail` if it is visible. Test results: `mauro-files/docs/video-upscale-notes.md`.

`joycaption_dataset_captions.json` captions a folder of images for character LoRA training. `ImageBatchPath` reads every `.jpg/.jpeg/.png/.webp` in `image_dir` (absolute path, no subfolders) as a list, so the following nodes run once per image. Each image goes through `JC_adv` (JoyCaption Advanced). A `StringConcatenate` ("Trigger tag prefix") then prepends the character trigger (`s3xyv3n3r4, `) in code, since that's more reliable than asking the model. Finally `CaptionSaver` writes `<image stem>.txt` into the image's own folder.
- The captioning instruction lives in `JC_adv`'s `custom_prompt`. It reuses JoyCaption's own trained extra-option phrasing ("refer to them as …", "Do NOT include information about people/characters that cannot be changed…"), which it follows better than free-form instructions. The default asks for ≤60 words and calls the subject "the woman". It covers scene, lighting, pose, clothing, hairstyle and framing, and leaves out permanent physical traits so those get learned into the trigger. That includes hair color and body piercings: only the hair *style* is described. Close-ups whose subject *is* a body part still leak traits like "large breasts", so review those captions by hand. If `custom_prompt` is cleared, the node falls back to `prompt_style` + `caption_length` + an optional `JC_ExtraOptions` node.
- Model `joycaption-beta-one` (`1038lab/llama-joycaption-beta-one`, bf16 weights) loaded as **`Maximum Savings (4-bit)`** (NF4, ~7–8GB VRAM). Tested on 2026-11-11 with 33 images in ~2:46.
  - **Don't use `Balanced (8-bit)`**: bitsandbytes' int8 matmul segfaults and kills the whole server whenever ComfyUI core's `comfy_kitchen` is imported. The crash reproduces outside ComfyUI with just `import comfy_kitchen`. No run flag helps (tried `--disable-dynamic-vram`, no custom nodes, no SageAttention, `cudaMallocAsync`).
  - **Don't use `joycaption-beta-one-fp8`**: under transformers 5 its compressed-tensors checkpoint loads with mismatched keys (`o_projweight` UNEXPECTED, `weight_scale` MISSING), so the weights are garbage.
- `CaptionSaver` with `overwrite=true` replaces existing captions. With false it writes `name_01.txt` instead of skipping, and there's no skip-existing option.
- Plain `run.sh` is enough.

`ace_step_1_5_m2m_retake.json` is an audio-to-audio ("retake"/variation) pipeline built on ACE-Step 1.5: `LoadAudio` → `VAEEncodeAudio` encodes an existing instrumental MP3 into the ACE-Step latent space (replacing the usual empty-latent start), then `KSampler` only partially denoises it (`denoise=0.4` by default) guided by a `TextEncodeAceStepAudio1.5` prompt, so the output stays close in structure/rhythm/key to the source while picking up the requested changes — same idea as Suno's "create variation from audio". Manually adapted from ComfyUI's official `audio_ace_step_1_5_checkpoint` template (`comfyui_workflow_templates_json` package), since the shipped ACE-Step 1.5 templates are text-to-audio only — no img2img/retake example exists upstream yet. Uses the single-file `ace_step_1.5_turbo_aio.safetensors` checkpoint (model+text encoder+VAE bundled), downloaded via `download-ace-step.sh`. The turbo checkpoint is distilled for an 8-step full schedule, so partial-denoise quality at very low `denoise` may be inconsistent — untested on Mauro's hardware as of 2026-08-16, `steps`/`denoise` are starting points to tune.

## Guardrails

- Don't revert the `main.py` execution-time-formatting change — it's intentional.
- Anything outside `mauro-files/` and the tracked `user/default/` files is upstream ComfyUI core: follow `AGENTS.md` (minimal diffs, no telemetry/internet requests, respect architecture boundaries).
- Never run `git push` (per global user rules) — only commit locally unless explicitly asked otherwise.
