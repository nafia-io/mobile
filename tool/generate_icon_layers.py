#!/usr/bin/env python3
"""Regenerate the Android adaptive-icon layers from assets/icon/icon.png.

Run this whenever icon.png changes, then `dart run flutter_launcher_icons`:

    python3 tool/generate_icon_layers.py && dart run flutter_launcher_icons

## Why this script exists

icon.png is a *square* app icon: the brand mark on a solid blue field, filling
72.5% of the tile. Android 8+ can't use that directly — it composites two
108dp layers and masks them to the launcher's shape, so a square tile gets
shrunk inside a white container (which is the bug this fixes).

The artwork is exactly #F7F3EC composited over #2055D0 along a linear alpha
ramp (verified to within 2/255), so the mark's alpha recovers losslessly from
the red channel. Background becomes a flat colour layer; foreground becomes
the mark alone on transparency.

## The sizing math

Three separate shrinks stack up, and missing any one makes the mark too small:

  1. flutter_launcher_icons wraps the foreground in `<inset android:inset=
     "16%">`, so the drawable only fills the middle 68% of the layer.
  2. Android masks to the inner 72dp of the 108dp layer (66.7%) — the outer
     18dp per side is reserved for parallax/pulse effects.
  3. Only the central 66dp circle is *guaranteed* unmasked across launchers.

So a mark drawn at fraction F of this canvas ends up at F * 0.68 / 0.667 of
what the user actually sees. TARGET_VISIBLE_FRAC is specified in terms of that
final visible size and back-solved, so the constant means what it says.
"""
from PIL import Image

SRC = "assets/icon/icon.png"
BG = (32, 85, 208)     # #2055D0 — must match adaptive_icon_background
FG = (247, 243, 236)   # #F7F3EC — brand cream
CANVAS = 1024

FLI_INSET = 0.16               # flutter_launcher_icons' hardcoded foreground inset
MASK_FRAC = 72 / 108           # masked/visible region of the 108dp layer
SAFE_DIAMETER_DP = 66          # guaranteed-unmasked circle
TARGET_VISIBLE_FRAC = 0.76     # mark width as a fraction of the visible region

# Back-solve the fraction of *this* canvas to draw at.
target_w_frac = TARGET_VISIBLE_FRAC * MASK_FRAC / (1 - 2 * FLI_INSET)


def main() -> None:
    im = Image.open(SRC).convert("RGB")
    w, h = im.size
    px = im.load()

    alpha = Image.new("L", (w, h))
    ap = alpha.load()
    denom = FG[0] - BG[0]
    for y in range(h):
        for x in range(w):
            a = (px[x, y][0] - BG[0]) / denom
            ap[x, y] = max(0, min(255, round(a * 255)))

    bbox = alpha.getbbox()
    tw = round(CANVAS * target_w_frac)
    th = round((bbox[3] - bbox[1]) * tw / (bbox[2] - bbox[0]))

    # Assert the mark stays inside the guaranteed-safe circle after the inset.
    final_w_dp = target_w_frac * (1 - 2 * FLI_INSET) * 108
    final_h_dp = final_w_dp * th / tw
    half_diag = ((final_w_dp / 2) ** 2 + (final_h_dp / 2) ** 2) ** 0.5
    safe_r = SAFE_DIAMETER_DP / 2
    assert half_diag <= safe_r, (
        f"mark escapes the {SAFE_DIAMETER_DP}dp safe circle: "
        f"half-diagonal {half_diag:.1f}dp > radius {safe_r}dp"
    )

    def build(fill, gamma, out):
        a = alpha if gamma == 1.0 else alpha.point(
            lambda v: round(255 * ((v / 255) ** gamma))
        )
        mark = Image.new("RGBA", (w, h), fill + (0,))
        mark.putalpha(a)
        mark = mark.crop(bbox).resize((tw, th), Image.LANCZOS)
        canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
        # No mask arg: the destination region is empty, so this is a straight
        # overwrite. Pasting *with* `mark` as its own mask instead blends each
        # semi-transparent pixel's RGB toward the canvas's incidental (0,0,0)
        # fill before alpha is applied — darkening/muddying the whole mark
        # once composited over anything but black.
        canvas.paste(mark, ((CANVAS - tw) // 2, (CANVAS - th) // 2))
        canvas.save(out)
        print(f"  wrote {out}  mark {tw}x{th}px")

    print(f"drawing mark at {target_w_frac*100:.1f}% of canvas "
          f"-> {TARGET_VISIBLE_FRAC*100:.0f}% of visible region")
    print(f"  safe-zone check: half-diagonal {half_diag:.1f}dp <= {safe_r}dp radius OK")
    build(FG, 1.0, "assets/icon/icon_foreground.png")
    # Themed (Material You) icons are tinted flat by the launcher, so nudge the
    # gradient solid-ward or the silhouette washes out.
    build((255, 255, 255), 0.7, "assets/icon/icon_monochrome.png")


if __name__ == "__main__":
    main()
