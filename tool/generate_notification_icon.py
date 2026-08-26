#!/usr/bin/env python3
"""Generate the Android status-bar notification icon from assets/icon/icon.png.

Run whenever icon.png changes:

    python3 tool/generate_notification_icon.py

## Why this exists, and why it's separate from generate_icon_layers.py

Android status-bar/notification icons follow a completely different sizing
convention from adaptive launcher icons: no 108dp layer, no mask, no 66dp
"guaranteed safe" circle — just a small square glyph (24dp @ mdpi, scaling up
per density bucket) that the OS renders as a flat white silhouette regardless
of source color (any RGB is discarded; only alpha survives). Reusing
generate_icon_layers.py's TARGET_VISIBLE_FRAC/safe-zone math here would be
solving the wrong problem — that math exists specifically to keep the mark
inside the adaptive-icon mask's safe circle, which doesn't apply here.

What IS reused: the alpha-recovery trick. icon.png is the brand mark in
cream (#F7F3EC) on solid blue (#2055D0) — see generate_icon_layers.py's
docstring for why that composite recovers the mark's alpha losslessly from
the red channel alone. Same source, same extraction, different target
canvas/sizing for a different consumer.

Output: standard density-bucket PNGs (Android's own convention for a
notification icon — no vector source exists to draw from, since the alpha
comes from photographic/gradient data, not clean paths), replacing the
temporary @mipmap/ic_launcher reference used as a placeholder.
"""
from PIL import Image

SRC = "assets/icon/icon.png"
BG = (32, 85, 208)  # #2055D0 — must match adaptive_icon_background

# Standard Android notification-icon sizes per density bucket (24dp base).
DENSITIES = {
    "mdpi": 24,
    "hdpi": 36,
    "xhdpi": 48,
    "xxhdpi": 72,
    "xxxhdpi": 96,
}

# icon.png's mark is a thin, low-contrast gradient shape to begin with — at
# actual notification-bar size (mdpi is a 24px square) a conservative fill
# fraction reads as an indistinct smudge, not a recognizable glyph. Sized up
# near the tile's edge instead — checked at true 24px scale composited on
# black, not just at a zoomed-in preview size where softness is invisible.
TARGET_FRAC = 0.92


def main() -> None:
    im = Image.open(SRC).convert("RGB")
    w, h = im.size
    px = im.load()

    alpha = Image.new("L", (w, h))
    ap = alpha.load()
    denom = 247 - BG[0]  # FG red (#F7F3EC) minus BG red
    for y in range(h):
        for x in range(w):
            a = (px[x, y][0] - BG[0]) / denom
            ap[x, y] = max(0, min(255, round(a * 255)))

    # Same fix as generate_icon_layers.py's monochrome layer: a notification
    # icon is flattened to one flat color at a tiny size, so the raw gradient
    # alpha washes out into an indistinct blur. Gamma below 1 pushes mid-tones
    # toward opaque, giving a crisper silhouette at status-bar scale.
    GAMMA = 0.3
    solid_alpha = alpha.point(lambda v: round(255 * ((v / 255) ** GAMMA)))

    bbox = solid_alpha.getbbox()
    mark = Image.new("RGBA", (w, h), (255, 255, 255, 0))
    mark.putalpha(solid_alpha)
    mark = mark.crop(bbox)

    for density, canvas_px in DENSITIES.items():
        tw = round(canvas_px * TARGET_FRAC)
        th = round(mark.height * tw / mark.width)
        resized = mark.resize((tw, th), Image.LANCZOS)
        canvas = Image.new("RGBA", (canvas_px, canvas_px), (0, 0, 0, 0))
        canvas.paste(resized, ((canvas_px - tw) // 2, (canvas_px - th) // 2), resized)
        out_dir = f"android/app/src/main/res/drawable-{density}"
        out_path = f"{out_dir}/ic_notification.png"
        canvas.save(out_path)
        print(f"  wrote {out_path}  ({canvas_px}x{canvas_px}, glyph {tw}x{th})")


if __name__ == "__main__":
    main()
