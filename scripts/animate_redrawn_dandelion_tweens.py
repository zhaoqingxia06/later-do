#!/usr/bin/env python3
"""Build a smoother 5-second animation from 12 keys plus 11 redrawn in-betweens."""

from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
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
    background = tuple(round(value) for value in ImageStat.Stat(frame.crop((8, 8, 48, 48))).mean)
    canvas = Image.new("RGB", size, background)
    canvas.paste(resized, ((target_width - resized.width) // 2, 0))
    return canvas


def flower_head_center(frame: Image.Image) -> tuple[float, float] | None:
    array = np.asarray(frame)
    red, green, blue = array[:, :, 0], array[:, :, 1], array[:, :, 2]
    orange = (red > 185) & (green > 105) & (green < 205) & (blue < 115) & ((red - green) > 35)
    ys, xs = np.nonzero(orange)
    if len(xs) < 100:
        return None
    return float(np.median(xs)), float(np.median(ys))


def stabilize(frames: list[Image.Image]) -> list[Image.Image]:
    centers = [center for frame in frames if (center := flower_head_center(frame)) is not None]
    target_x = float(np.median([center[0] for center in centers]))
    target_y = float(np.median([center[1] for center in centers]))
    stabilized: list[Image.Image] = []
    for frame in frames:
        center = flower_head_center(frame)
        if center is None:
            stabilized.append(frame)
            continue
        dx = round(target_x - center[0])
        dy = round(target_y - center[1])
        background = tuple(round(value) for value in ImageStat.Stat(frame.crop((8, 8, 48, 48))).mean)
        canvas = Image.new("RGB", frame.size, background)
        canvas.paste(frame, (dx, dy))
        stabilized.append(canvas)
    return stabilized


def frame_at(frames: list[Image.Image], times: list[float], position: float) -> Image.Image:
    if position >= 1.0:
        return frames[-1]
    for index in range(len(times) - 1):
        if times[index] <= position < times[index + 1]:
            local = (position - times[index]) / (times[index + 1] - times[index])
            return Image.blend(frames[index], frames[index + 1], smoothstep(local))
    return frames[-1]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("key_sheet", type=Path)
    parser.add_argument("tween_sheet", type=Path)
    parser.add_argument("output_dir", type=Path)
    parser.add_argument("gif", type=Path)
    parser.add_argument("--fps", type=int, default=24)
    parser.add_argument("--seconds", type=int, default=5)
    args = parser.parse_args()

    keys = [fit_frame(frame, (808, 632)) for frame in split_sheet(Image.open(args.key_sheet).convert("RGB"))]
    tweens = [fit_frame(frame, (808, 632)) for frame in split_sheet(Image.open(args.tween_sheet).convert("RGB"))]

    poses: list[Image.Image] = []
    for index in range(11):
        poses.extend([keys[index], tweens[index]])
    poses.append(keys[11])
    poses = stabilize(poses)

    # 23 drawn poses + one duplicated full-open pose for a clean 0.6-second breathing pause.
    full_open_index = 12
    poses.insert(full_open_index + 1, poses[full_open_index])
    opening_times = [0.44 * index / full_open_index for index in range(full_open_index + 1)]
    closing_count = len(poses) - (full_open_index + 2)
    times = opening_times + [0.56] + [0.61 + 0.39 * index / closing_count for index in range(1, closing_count + 1)]

    args.output_dir.mkdir(parents=True, exist_ok=True)
    frame_count = args.fps * args.seconds
    gif_frames: list[Image.Image] = []
    for index in range(frame_count):
        position = index / (frame_count - 1)
        frame = frame_at(poses, times, position)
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
