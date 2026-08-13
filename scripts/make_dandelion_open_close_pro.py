#!/usr/bin/env python3
"""Animate the original dandelion with articulated seed-folding motion."""

from __future__ import annotations

import argparse
import colorsys
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage


def smoothstep(value: float) -> float:
    return value * value * (3.0 - 2.0 * value)


def lerp(start: float, end: float, amount: float) -> float:
    return start + (end - start) * amount


def ease_out_back(value: float, overshoot: float = 0.58) -> float:
    shifted = value - 1.0
    return 1.0 + (overshoot + 1.0) * shifted**3 + overshoot * shifted**2


def crown_scale(position: float) -> float:
    closed = 0.72
    if position < 0.08:
        return closed
    if position < 0.13:
        return lerp(closed, 0.69, smoothstep((position - 0.08) / 0.05))
    if position < 0.39:
        return lerp(0.69, 1.0, ease_out_back((position - 0.13) / 0.26))
    if position < 0.56:
        local = (position - 0.39) / 0.17
        return 1.0 + 0.004 * (1.0 - abs(2.0 * local - 1.0))
    if position < 0.62:
        return lerp(1.0, 1.018, smoothstep((position - 0.56) / 0.06))
    if position < 0.90:
        return lerp(1.018, 0.69, smoothstep((position - 0.62) / 0.28))
    if position < 0.95:
        return lerp(0.69, closed, smoothstep((position - 0.90) / 0.05))
    return closed


def subject_mask(image: Image.Image) -> Image.Image:
    rgb = image.convert("RGB")
    mask = Image.new("L", image.size, 0)
    output = mask.load()
    pixels = rgb.load()
    for y in range(image.height):
        for x in range(image.width):
            r, g, b = pixels[x, y]
            _, saturation, _ = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if saturation > 0.18:
                output[x, y] = 255
    return mask.filter(ImageFilter.GaussianBlur(0.25))


def extract_seed_components(puff: Image.Image) -> tuple[Image.Image, list[tuple[Image.Image, float]]]:
    rgb = np.asarray(puff.convert("RGB"))
    height, width, _ = rgb.shape
    yy, xx = np.ogrid[:height, :width]
    center_x = width / 2
    center_y = height / 2
    inside = (xx - center_x) ** 2 + (yy - center_y) ** 2 < (min(width, height) * 0.485) ** 2

    # The seed silhouettes are the clean brightest shapes; the grainy halo is excluded by
    # connected-component size. This keeps every extracted seed pixel from the original art.
    bright = (
        (rgb[:, :, 0] > 245)
        & (rgb[:, :, 1] > 242)
        & (rgb[:, :, 2] > 232)
        & inside
    )
    labels, count = ndimage.label(bright)
    components: list[tuple[np.ndarray, float]] = []
    combined = np.zeros((height, width), dtype=bool)
    for label_index in range(1, count + 1):
        component = labels == label_index
        size = int(component.sum())
        if not 250 <= size <= 1700:
            continue
        center = ndimage.center_of_mass(component)
        cy, cx = float(center[0]), float(center[1])
        radial_distance = math.hypot(cx - center_x, cy - center_y)
        if radial_distance < 35:
            continue
        combined |= component
        original_angle = math.atan2(cy - center_y, cx - center_x)
        components.append((component, original_angle))

    # Remove seed silhouettes from the quiet halo using nearest surrounding original texture.
    fill_mask = ndimage.binary_dilation(combined, iterations=3)
    _, nearest = ndimage.distance_transform_edt(fill_mask, return_indices=True)
    clean = rgb.copy()
    clean[fill_mask] = rgb[nearest[0][fill_mask], nearest[1][fill_mask]]
    clean_base = Image.fromarray(clean, "RGB").convert("RGBA")

    seed_layers: list[tuple[Image.Image, float]] = []
    for component, original_angle in components:
        expanded = ndimage.binary_dilation(component, iterations=2)
        matte = Image.fromarray((expanded * 255).astype(np.uint8), "L").filter(ImageFilter.GaussianBlur(0.65))
        layer = Image.new("RGBA", puff.size, (0, 0, 0, 0))
        layer.paste(puff, (0, 0), matte)
        seed_layers.append((layer, original_angle))
    return clean_base, seed_layers


def articulated_crown(
    base: Image.Image,
    seeds: list[tuple[Image.Image, float]],
    open_amount: float,
) -> Image.Image:
    result = base.copy()
    center = (base.width / 2, base.height / 2)
    fold_amount = 1.0 - open_amount
    top_angle = -math.pi / 2
    fan_width = 0.12

    # Far-side seeds first produces natural overlap in the folded bud.
    for layer, original_angle in sorted(seeds, key=lambda item: math.sin(item[1])):
        delta_from_top = (original_angle - top_angle + math.pi) % (2 * math.pi) - math.pi
        closed_angle = top_angle + delta_from_top * fan_width
        delta_image_angle = (closed_angle - original_angle) * fold_amount
        rotated = layer.rotate(
            -math.degrees(delta_image_angle),
            resample=Image.Resampling.BICUBIC,
            center=center,
            expand=False,
        )
        result.alpha_composite(rotated)
    return result


def make_frames(source: Path, output_dir: Path, gif_path: Path, fps: int, seconds: int) -> None:
    image = Image.open(source).convert("RGBA")
    width, height = image.size
    output_dir.mkdir(parents=True, exist_ok=True)
    flat_background = Image.new("RGBA", image.size, image.getpixel((0, 0)))

    center_x = int(round(width * 0.501))
    center_y = int(round(height * 0.483))
    radius = int(round(min(width, height) * 0.401))
    puff_box = (center_x - radius, center_y - radius, center_x + radius, center_y + radius)
    puff = image.crop(puff_box)

    circular_alpha = Image.new("L", puff.size, 0)
    draw = ImageDraw.Draw(circular_alpha)
    draw.ellipse((2, 2, puff.width - 2, puff.height - 2), fill=255)
    circular_alpha = circular_alpha.filter(ImageFilter.GaussianBlur(2.2))
    puff.putalpha(circular_alpha)
    clean_base, seed_layers = extract_seed_components(puff)
    clean_base.putalpha(circular_alpha)

    fixed_subject = Image.new("RGBA", image.size, (0, 0, 0, 0))
    fixed_subject.paste(image, (0, 0), subject_mask(image))

    frame_count = fps * seconds
    gif_frames: list[Image.Image] = []
    for index in range(frame_count):
        position = index / (frame_count - 1)
        scale = crown_scale(position)
        open_amount = min(1.0, max(0.0, (scale - 0.69) / 0.31))

        if open_amount > 0.995 and abs(scale - 1.0) < 0.008:
            moving_crown = puff.copy()
        else:
            moving_crown = articulated_crown(clean_base, seed_layers, open_amount)

        target_size = max(2, int(round(puff.width * scale)))
        transformed = moving_crown.resize((target_size, target_size), Image.Resampling.LANCZOS)
        frame = flat_background.copy()
        frame.alpha_composite(
            transformed,
            (center_x - target_size // 2, center_y - target_size // 2),
        )
        frame.alpha_composite(fixed_subject)

        frame_path = output_dir / f"frame-{index:04d}.png"
        frame.convert("RGB").save(frame_path, quality=95)
        if index % 2 == 0:
            gif_frames.append(frame.convert("RGB").resize((606, 474), Image.Resampling.LANCZOS))

    gif_frames[0].save(
        gif_path,
        save_all=True,
        append_images=gif_frames[1:],
        duration=round(2000 / fps),
        loop=0,
        optimize=False,
        disposal=2,
    )


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("source", type=Path)
    parser.add_argument("output_dir", type=Path)
    parser.add_argument("gif", type=Path)
    parser.add_argument("--fps", type=int, default=24)
    parser.add_argument("--seconds", type=int, default=5)
    args = parser.parse_args()
    make_frames(args.source, args.output_dir, args.gif, args.fps, args.seconds)


if __name__ == "__main__":
    main()
