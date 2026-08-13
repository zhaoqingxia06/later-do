#!/usr/bin/env python3
"""Create a 5-second open/close animation while preserving source pixels."""

from __future__ import annotations

import argparse
import colorsys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter


def smoothstep(value: float) -> float:
    return value * value * (3.0 - 2.0 * value)


def lerp(start: float, end: float, amount: float) -> float:
    return start + (end - start) * amount


def ease_out_back(value: float, overshoot: float = 0.72) -> float:
    shifted = value - 1.0
    return 1.0 + (overshoot + 1.0) * shifted**3 + overshoot * shifted**2


def crown_scale(position: float) -> float:
    """Animator-tuned timing: hold, anticipate, bloom, breathe, close, settle."""
    closed = 0.68
    if position < 0.08:
        return closed
    if position < 0.13:
        return lerp(closed, 0.65, smoothstep((position - 0.08) / 0.05))
    if position < 0.39:
        return lerp(0.65, 1.0, ease_out_back((position - 0.13) / 0.26))
    if position < 0.56:
        # Almost imperceptible living hold, without changing the drawing.
        local = (position - 0.39) / 0.17
        return 1.0 + 0.006 * (1.0 - abs(2.0 * local - 1.0))
    if position < 0.62:
        return lerp(1.0, 1.025, smoothstep((position - 0.56) / 0.06))
    if position < 0.90:
        return lerp(1.025, 0.65, smoothstep((position - 0.62) / 0.28))
    if position < 0.95:
        return lerp(0.65, closed, smoothstep((position - 0.90) / 0.05))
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
            # Lock only the intentionally colored flower head, sepals and stem.
            # The warm off-white crown texture must stay exclusively in the moving layer.
            if saturation > 0.18:
                output[x, y] = 255
    return mask.filter(ImageFilter.GaussianBlur(0.25))


def make_frames(source: Path, output_dir: Path, gif_path: Path, fps: int, seconds: int) -> None:
    image = Image.open(source).convert("RGBA")
    width, height = image.size
    output_dir.mkdir(parents=True, exist_ok=True)

    background_color = image.getpixel((0, 0))
    flat_background = Image.new("RGBA", image.size, background_color)

    # The source puff occupies an almost exact circle centered around (405, 305).
    center_x = int(round(width * 0.501))
    center_y = int(round(height * 0.483))
    radius = int(round(min(width, height) * 0.401))
    puff_box = (center_x - radius, center_y - radius, center_x + radius, center_y + radius)
    puff = image.crop(puff_box)

    puff_alpha = Image.new("L", puff.size, 0)
    draw = ImageDraw.Draw(puff_alpha)
    inset = 2
    draw.ellipse((inset, inset, puff.width - inset, puff.height - inset), fill=255)
    puff_alpha = puff_alpha.filter(ImageFilter.GaussianBlur(2.2))
    puff.putalpha(puff_alpha)

    fixed_mask = subject_mask(image)
    fixed_subject = Image.new("RGBA", image.size, (0, 0, 0, 0))
    fixed_subject.paste(image, (0, 0), fixed_mask)

    frame_count = fps * seconds
    gif_frames: list[Image.Image] = []
    for index in range(frame_count):
        position = index / (frame_count - 1)
        scale = crown_scale(position)

        # Preserve the artist's circle and every internal proportion at all times.
        target_width = max(2, int(round(puff.width * scale)))
        target_height = max(2, int(round(puff.height * scale)))
        transformed = puff.resize((target_width, target_height), Image.Resampling.LANCZOS)

        frame = flat_background.copy()
        paste_x = center_x - target_width // 2
        paste_y = center_y - target_height // 2
        frame.alpha_composite(transformed, (paste_x, paste_y))
        frame.alpha_composite(fixed_subject)

        frame_path = output_dir / f"frame-{index:04d}.png"
        frame.convert("RGB").save(frame_path, quality=95)

        if index % 2 == 0:  # 12 fps preview GIF; MP4 remains 24 fps.
            preview = frame.convert("RGB").resize((606, 474), Image.Resampling.LANCZOS)
            gif_frames.append(preview)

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
