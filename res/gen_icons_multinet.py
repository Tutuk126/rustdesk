#!/usr/bin/env python3
"""Generate Windows .ico and Flutter/Rust PNG branding assets from logo-multinet.png."""

from pathlib import Path
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
SRC_ICON = REPO_ROOT / "logo-multinet.png"
PARENT_LOGOS = REPO_ROOT.parent / "MULTINET CONSULTING" / "Logos"
LIGHT_BANNER = PARENT_LOGOS / "logo-horizontal-oscuro.png"
DARK_BANNER = PARENT_LOGOS / "logo-horizontal-blanco.png"

ICO_SIZES = [(16, 16), (20, 20), (24, 24), (32, 32), (40, 40), (48, 48), (64, 64), (96, 96), (128, 128), (256, 256)]


def fit_square(img: Image.Image, size: int) -> Image.Image:
    rgba = img.convert("RGBA")
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    scale = min(size / rgba.width, size / rgba.height)
    w = max(1, round(rgba.width * scale))
    h = max(1, round(rgba.height * scale))
    resized = rgba.resize((w, h), Image.Resampling.LANCZOS)
    canvas.paste(resized, ((size - w) // 2, (size - h) // 2), resized)
    return canvas


def fit_banner(img: Image.Image, max_w: int = 600, max_h: int = 120) -> Image.Image:
    rgba = img.convert("RGBA")
    scale = min(max_w / rgba.width, max_h / rgba.height)
    w = max(1, round(rgba.width * scale))
    h = max(1, round(rgba.height * scale))
    return rgba.resize((w, h), Image.Resampling.LANCZOS)


def main() -> None:
    if not SRC_ICON.is_file():
        raise FileNotFoundError(f"Missing {SRC_ICON}")

    base = Image.open(SRC_ICON).convert("RGBA")
    base_512 = fit_square(base, 512)

    for ico_rel in (
        "res/icon.ico",
        "flutter/windows/runner/resources/app_icon.ico",
        "flutter/assets/icon.ico",
    ):
        out = REPO_ROOT / ico_rel
        out.parent.mkdir(parents=True, exist_ok=True)
        base_512.save(out, format="ICO", sizes=ICO_SIZES)

    fit_square(base, 32).save(REPO_ROOT / "res/tray-icon.ico", format="ICO", sizes=[(32, 32)])

    png_targets = {
        "res/32x32.png": 32,
        "res/64x64.png": 64,
        "res/128x128.png": 128,
        "res/128x128@2x.png": 256,
        "res/icon.png": 512,
        "flutter/assets/icon.png": 256,
    }
    for rel, sz in png_targets.items():
        out = REPO_ROOT / rel
        out.parent.mkdir(parents=True, exist_ok=True)
        fit_square(base, sz).save(out, format="PNG")

    if LIGHT_BANNER.is_file():
        banner_light = fit_banner(Image.open(LIGHT_BANNER))
        banner_light.save(REPO_ROOT / "flutter/assets/logo_light.png", format="PNG")
        banner_light.save(REPO_ROOT / "flutter/assets/logo.png", format="PNG")
    else:
        fit_square(base, 120).save(REPO_ROOT / "flutter/assets/logo.png", format="PNG")

    if DARK_BANNER.is_file():
        fit_banner(Image.open(DARK_BANNER)).save(REPO_ROOT / "flutter/assets/logo_dark.png", format="PNG")

    print("Multinet icons and logos generated successfully.")


if __name__ == "__main__":
    main()
