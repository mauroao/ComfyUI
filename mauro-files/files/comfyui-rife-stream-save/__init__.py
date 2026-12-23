import json
import os
from fractions import Fraction

import av
from av.video.reformatter import ColorPrimaries, ColorRange, Colorspace, ColorTrc

import folder_paths
import nodes
from comfy.cli_args import args
from comfy.utils import ProgressBar
from comfy_api.latest import ComfyExtension, io, ui

RIFE_NODE = "RIFE VFI"
RIFE_CHECKPOINT = "rife47.pth"
PAIRS_PER_CHUNK = 32


def interpolate(frames, multiplier):
    rife_class = nodes.NODE_CLASS_MAPPINGS.get(RIFE_NODE)
    if rife_class is None:
        raise RuntimeError(f"Node '{RIFE_NODE}' not found. Install comfyui-frame-interpolation.")
    return rife_class().vfi(
        ckpt_name=RIFE_CHECKPOINT,
        frames=frames,
        clear_cache_after_n_frames=PAIRS_PER_CHUNK * 2,
        multiplier=multiplier,
        fast_mode=True,
        ensemble=True,
    )[0]


def interpolated_chunks(images, multiplier):
    last_index = len(images) - 1
    start = 0
    while True:
        end = min(start + PAIRS_PER_CHUNK, last_index)
        chunk = images[start:end + 1]
        if multiplier > 1 and len(chunk) > 1:
            chunk = interpolate(chunk, multiplier)
        is_last = end == last_index
        yield end + 1, chunk if is_last else chunk[:-1]
        if is_last:
            return
        start = end


def tag_color(target):
    target.color_primaries = ColorPrimaries.BT709
    target.color_trc = ColorTrc.IEC61966_2_1
    target.colorspace = Colorspace.ITU709
    target.color_range = ColorRange.MPEG


def write_video(path, images, multiplier, fps, crf, metadata):
    progress = ProgressBar(len(images))
    with av.open(path, "w", options={"movflags": "use_metadata_tags+faststart"}) as output:
        for key, value in metadata.items():
            output.metadata[key] = json.dumps(value)
        stream = output.add_stream("libx264", rate=fps)
        stream.height, stream.width = images.shape[1:3]
        stream.pix_fmt = "yuv420p"
        stream.options = {"crf": str(crf)}
        tag_color(stream.codec_context)

        for source_frames_done, chunk in interpolated_chunks(images, multiplier):
            for image in chunk:
                pixels = (image * 255).clamp(0, 255).byte().cpu().numpy()
                frame = av.VideoFrame.from_ndarray(pixels, format="rgb24")
                frame = frame.reformat(format="yuv420p", dst_colorspace=Colorspace.ITU709)
                tag_color(frame)
                output.mux(stream.encode(frame))
            progress.update_absolute(source_frames_done)
        output.mux(stream.encode(None))


class RifeInterpolateSaveVideo(io.ComfyNode):
    @classmethod
    def define_schema(cls):
        return io.Schema(
            node_id="RifeInterpolateSaveVideo",
            display_name="RIFE Interpolate & Save Video",
            category="video",
            description="Interpolates with RIFE in small chunks and writes each one straight to an MP4, so the interpolated frames never accumulate in RAM.",
            inputs=[
                io.Image.Input("images"),
                io.Float.Input("source_fps", default=24.0, min=1.0, max=120.0, step=0.001, tooltip="Frame rate before interpolation. The output frame rate is source_fps x multiplier."),
                io.Int.Input("multiplier", default=2, min=1, max=8, tooltip="1 saves the frames without interpolation."),
                io.Int.Input("crf", default=18, min=0, max=51, tooltip="H.264 quality. Lower values produce higher quality and larger files."),
                io.String.Input("filename_prefix", default="video/upscaled/vid"),
            ],
            outputs=[],
            hidden=[io.Hidden.prompt, io.Hidden.extra_pnginfo],
            is_output_node=True,
        )

    @classmethod
    def execute(cls, images, source_fps, multiplier, crf, filename_prefix) -> io.NodeOutput:
        height, width = (size - size % 2 for size in images.shape[1:3])
        images = images[:, :height, :width, :3]
        folder, filename, counter, subfolder, _ = folder_paths.get_save_image_path(
            filename_prefix, folder_paths.get_output_directory(), width, height
        )
        file = f"{filename}_{counter:05}_.mp4"
        path = os.path.join(folder, file)

        metadata = {}
        if not args.disable_metadata:
            metadata.update(cls.hidden.extra_pnginfo or {})
            if cls.hidden.prompt is not None:
                metadata["prompt"] = cls.hidden.prompt

        fps = Fraction(round(source_fps * 1000), 1000) * multiplier
        try:
            write_video(path, images, multiplier, fps, crf, metadata)
        except BaseException:
            if os.path.exists(path):
                os.remove(path)
            raise
        return io.NodeOutput(ui=ui.PreviewVideo([ui.SavedResult(file, subfolder, io.FolderType.output)]))


class RifeStreamSaveExtension(ComfyExtension):
    async def get_node_list(self) -> list[type[io.ComfyNode]]:
        return [RifeInterpolateSaveVideo]


async def comfy_entrypoint() -> RifeStreamSaveExtension:
    return RifeStreamSaveExtension()
