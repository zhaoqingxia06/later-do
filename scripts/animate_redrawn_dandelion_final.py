#!/usr/bin/env python3
"""Final 29-pose dandelion animation with targeted full-bloom breakdowns."""

from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageStat


def smoothstep(value: float) -> float:
    return value * value * (3.0 - 2.0 * value)


def orange_bbox(frame: Image.Image) -> tuple[int, int, int, int]:
    array = np.asarray(frame.convert("RGB"))
    red, green, blue = array[:, :, 0], array[:, :, 1], array[:, :, 2]
    mask = (red > 185) & (green > 105) & (green < 205) & (blue < 115) & ((red - green) > 35)
    ys, xs = np.nonzero(mask)
    if len(xs) < 100:
        raise ValueError("Could not detect orange flower head")
    return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def split_sheet(sheet: Image.Image, columns: int, rows: int) -> list[Image.Image]:
    frames: list[Image.Image] = []
    for row in range(rows):
        top = round(row * sheet.height / rows) + 10
        bottom = round((row + 1) * sheet.height / rows) - 10
        for column in range(columns):
            left = round(column * sheet.width / columns) + 10
            right = round((column + 1) * sheet.width / columns) - 10
            frames.append(sheet.crop((left, top, right, bottom)).convert("RGB"))
    return frames


def normalize_frame(
    frame: Image.Image,
    canvas_size: tuple[int, int] = (808, 632),
    target_head_width: int = 142,
    target_head_center: tuple[int, int] = (404, 318),
) -> Image.Image:
    left, top, right, bottom = orange_bbox(frame)
    scale = target_head_width / (right - left)
    resized = frame.resize((round(frame.width * scale), round(frame.height * scale)), Image.Resampling.LANCZOS)
    scaled_center_x = ((left + right) / 2) * scale
    scaled_center_y = ((top + bottom) / 2) * scale
    paste_x = round(target_head_center[0] - scaled_center_x)
    paste_y = round(target_head_center[1] - scaled_center_y)
    background = tuple(round(value) for value in ImageStat.Stat(frame.crop((8, 8, 48, 48))).mean)
    canvas = Image.new("RGB", canvas_size, background)
    canvas.paste(resized, (paste_x, paste_y))
    return canvas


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
    parser.add_argument("breakdown_sheet", type=Path)
    parser.add_argument("output_dir", type=Path)
    parser.add_argument("gif", type=Path)
    parser.add_argument("--fps", type=int, default=24)
    parser.add_argument("--seconds", type=int, default=5)
    args = parser.parse_args()

    keys = [normalize_frame(frame) for frame in split_sheet(Image.open(args.key_sheet), 4, 3)]
    tweens = [normalize_frame(frame) for frame in split_sheet(Image.open(args.tween_sheet), 4, 3)]
    breakdowns = [normalize_frame(frame) for frame in split_sheet(Image.open(args.breakdown_sheet), 4, 2)]

    poses: list[Image.Image] = []
    for index in range(5):
        poses.extend([keys[index], tweens[index]])
    poses.append(keys[5])
    poses.extend(breakdowns[0:4])
    poses.append(keys[6])
    full_open_index = len(poses) - 1
    poses.append(keys[6])  # deliberate breathing hold
    poses.extend(breakdowns[4:7])
    poses.extend([keys[7], tweens[7], keys[8], tweens[8], keys[9], tweens[9], keys[10], tweens[10], keys[11]])

    opening_times = [0.44 * index / full_open_index for index in range(full_open_index + 1)]
    hold_index = full_open_index + 1
    remaining_count = len(poses) - hold_index - 1
    times = opening_times + [0.56] + [0.61 + 0.39 * index / remaining_count for index in range(1, remaining_count + 1)]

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
