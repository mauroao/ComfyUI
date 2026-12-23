# Video upscale notes

`user/default/workflows/video/video_upscale_relayvsr_2x.json` upscales an already-rendered raw video, independent of the generation pipeline. It uses RelayVSR X2 (native ComfyUI nodes, retrained by LightX2V for H3 output).

It replaced a SeedVR2 workflow, removed on 2026-12-23. SeedVR2 exaggerates skin: faint blotches in the source become wrinkles, veins and dark spots. ByteDance documents this in the model card.

## Test results (2026-12-22)

Tested on the 4060 Ti with two generic clips of ~5s at 544x736: a synthetic H3 clip and a stock clip that has a real 1080p version as ground truth. Values are contrast relative to the source resized with Lanczos, so 1.00 means unchanged. Wrinkles and blotches are measured on skin only, sharpness on the rest of the frame.

| Variant | H3 wrinkles | H3 blotches | H3 sharpness | Stock wrinkles | Stock blotches | Stock sharpness | Time per clip |
|---|---|---|---|---|---|---|---|
| Real 1080p | - | - | - | 1.03 | 1.00 | 1.15 | - |
| SeedVR2 3B (removed) | 1.33 | 1.10 | 1.65 | 1.37 | 1.11 | 1.79 | ~415s |
| RelayVSR 2x, `detail=1.0` | 1.16 | 1.04 | 1.39 | 1.18 | 1.06 | 1.58 | ~18-24s |
| RelayVSR 2x, `detail=0.6` | 1.08 | 1.02 | 1.18 | 1.09 | 1.03 | 1.29 | ~16s |
| RelayVSR 4x reduced | 1.18 | 1.04 | 1.41 | - | - | - | ~75s |

- The workflow defaults to `detail=0.7`, chosen by eye between 0.5 and 1.0. Times exclude RIFE.
- **Known weakness**: only every 15th frame goes through the big model, so sharpness pulses every 15 frames: +10-15% at `detail=1.0`, +7-11% at 0.6. Lower `detail` if it shows as breathing.
- RelayVSR does not repair blotches that are already in the source, it only amplifies them less.

## Untested alternative: FlashVSR (Alibaba)

Diffusion-based, processes frames in a continuous streaming window to avoid flicker. Works from ~4GB VRAM. ComfyUI nodes: https://github.com/1038lab/ComfyUI-FlashVSR
