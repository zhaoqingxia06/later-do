#!/usr/bin/env python3
"""Turn the redrawn 4x3 dandelion keyframe sheet into a 5-second animation."""

from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image, ImageStat


def smoothstep(value: float) -> float:
    return value * value * (3.0 - 2.0 * value)


def split_sheet(sheet: Image.Image) -> list[Image.Image]:
    frames: list[Image.Image] = []
    for row in range(3):
        top = round(row * sheet.height / 3) + 10
        bottom = round((row + 1) * sheet.height / 3) - 10
        for column in range(4):
            left = round(column * sheet.width / 4) + 10
            right = round((column + 1) * sheet.width / 4) - 10
            frames.append(sheet.crop((left, top, right, bottom)).convert("RGB"))
    return frames


def fit_frame(frame: Image.Image, size: tuple[int, int]) -> Image.Image:
    target_width, target_height = size
    scale = target_height / frame.height
    resized = frame.resize((round(frame.width * scale), target_height), Image.Resampling.LANCZOS)
    corner = frame.crop((8, 8, 48, 48))
    background = tuple(round(value) for value in ImageStat.Stat(corner).mean)
    canvas = Image.new("RGB", size, background)
    canvas.paste(resized, ((target_width - resized.width) // 2, 0))
    return canvas


def frame_at(keyframes: list[Image.Image], position: float) -> Image.Image:
    # Hand-timed exposure sheet: faster anticipation, deliberate full-open hold, soft close.
    times = [0.00, 0.08, 0.16, 0.24, 0.32, 0.40, 0.48, 0.67, 0.75, 0.83, 0.91, 1.00]
    if position >= 1.0:
        return keyframes[-1]
    for index in range(len(times) - 1):
        if times[index] <= position < times[index + 1]:
            local = (position - times[index]) / (times[index + 1] - times[index])
            return Image.blend(keyframes[index], keyframes[index + 1], smoothstep(local))
    return keyframes[-1]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("sheet", type=Path)
    parser.add_argument("output_dir", type=Path)
    parser.add_argument("gif", type=Path)
    parser.add_argument("--fps", type=int, default=24)
    parser.add_argument("--seconds", type=int, default=5)
    args = parser.parse_args()

    sheet = Image.open(args.sheet).convert("RGB")
    keyframes = [fit_frame(frame, (808, 632)) for frame in split_sheet(sheet)]
    args.output_dir.mkdir(parents=True, exist_ok=True)

    output_count = args.fps * args.seconds
    gif_frames: list[Image.Image] = []
    for index in range(output_count):
        position = index / (output_count - 1)
        frame = frame_at(keyframes, position)
        frame.save(args.output_dir / f"frame-{index:04d}.png")
        if index % 2 == 0:
            gif_frames.append(frame.resize((606, 474), Image.Resampling.LANCZOS))

    gif_frames[0].save(
        args.gif,
        save_all=True,
        append_images=gif_frames[1:],
        duration=round(2000 / args.fps),
        loop=0,
        optimize=False,
        disposal=2,
    )


if __name__ == "__main__":
    main()
