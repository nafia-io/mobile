"""Generates Nafia's onboarding illustrations as flutter_svg-safe SVG.

    python3 tool/generate_onboarding_illustrations.py assets/illustrations/onboarding

Every slide shares one motif — a gold-trimmed pointed arch (mihrab) with a
crescent finial, standing on a gold sill — so the tour reads as one set. The
same files are imported into the "Nafia — Onboarding & Login" Figma file as
editable vectors; regenerate here and re-upload rather than editing either copy
by hand.

Constraints honoured: no filters, no masks, no text, no CSS — only paths,
basic shapes, linear/radial gradients and clipPaths, so the same file renders
identically in Figma (createNodeFromSvg) and Flutter (flutter_svg).
"""
import math, os, random, sys

OUT = next((a for a in sys.argv[1:] if not a.startswith("--") and sys.argv[sys.argv.index(a) - 1] != "--login-out"), "out")
os.makedirs(OUT, exist_ok=True)

# ── Palette (from lib/config/theme.dart, extended with tints) ───────────────
BLUE = "#1D4ED8"; BLUE_DEEP = "#1E3A8A"; MIDNIGHT = "#0F1A33"
BLUE_SOFT = "#DCE6FF"; BLUE_50 = "#EFF6FF"
GOLD = "#C4962A"; GOLD_HI = "#E3B655"; GOLD_PALE = "#F3E2B3"; GOLD_LIGHT = "#FFFBEB"
CREAM = "#F7F3EC"; CREAM_HI = "#FCFAF5"; CREAM_LO = "#EFE7D8"; MUTED = "#EDE8DF"
LINE = "#E3D8C4"; LINE_DK = "#D5C6A8"
GREEN = "#059669"; GREEN_50 = "#D1FAE5"; SAGE = "#7FAE86"; SAGE_DK = "#4E8B62"
INK = "#1C1917"; INK2 = "#78716C"; INK3 = "#A8A29E"

W, H = 600, 720
CX = 300


def f(v):
    return f"{v:.1f}".rstrip("0").rstrip(".")


def pts(points):
    return " ".join(f"{f(x)},{f(y)}" for x, y in points)


def poly_path(points):
    return "M" + " L".join(f"{f(x)} {f(y)}" for x, y in points) + " Z"


# ── Geometry helpers ────────────────────────────────────────────────────────
def arch_path(x0, x1, top, spring, bottom, k=0.56, adx=0.165, ady=0.07):
    """Pointed (Persian) arch: straight jambs, two cubic shoulders meeting
    at a sharp apex."""
    w = x1 - x0
    cx = (x0 + x1) / 2
    c1y = spring - k * (spring - top)
    c2x, c2y = cx - w * adx, top + w * ady
    return (
        f"M{f(x0)} {f(bottom)} V{f(spring)} "
        f"C{f(x0)} {f(c1y)} {f(c2x)} {f(c2y)} {f(cx)} {f(top)} "
        f"C{f(2*cx-c2x)} {f(c2y)} {f(x1)} {f(c1y)} {f(x1)} {f(spring)} "
        f"V{f(bottom)} Z"
    )


def star8(cx, cy, R, rot=0.0):
    """Khatam: the 8-point star made of two overlapping squares."""
    r = R * math.cos(math.radians(45)) / math.cos(math.radians(22.5))
    p = []
    for i in range(16):
        a = math.radians(rot + i * 22.5 - 90)
        rr = R if i % 2 == 0 else r
        p.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return poly_path(p)


def star8i(cx, cy, R, rot=0.0):
    r = R * math.cos(math.radians(45)) / math.cos(math.radians(22.5))
    p = []
    for i in range(16):
        a = math.radians(rot + i * 22.5 - 90)
        rr = R if i % 2 == 0 else r
        p.append((round(cx + rr * math.cos(a)), round(cy + rr * math.sin(a))))
    return "M" + "L".join(f"{x} {y}" for x, y in p) + "Z"


def sparkle(cx, cy, s):
    """Four-point twinkle."""
    k = s * 0.22
    return (
        f"M{f(cx)} {f(cy-s)} Q{f(cx+k)} {f(cy-k)} {f(cx+s)} {f(cy)} "
        f"Q{f(cx+k)} {f(cy+k)} {f(cx)} {f(cy+s)} Q{f(cx-k)} {f(cy+k)} {f(cx-s)} {f(cy)} "
        f"Q{f(cx-k)} {f(cy-k)} {f(cx)} {f(cy-s)} Z"
    )


def crescent(cx, cy, R, r, dx, dy, n=90):
    """Outer disc minus an offset inner disc, sampled as a polygon (robust in
    every renderer, no arc-flag ambiguity)."""
    ix, iy = cx + dx, cy + dy
    outer = []
    for i in range(n * 4):
        a = 2 * math.pi * i / (n * 4)
        x, y = cx + R * math.cos(a), cy + R * math.sin(a)
        if (x - ix) ** 2 + (y - iy) ** 2 > r * r:
            outer.append((a, x, y))
    # rotate the outer list so it is one contiguous run
    angs = [a for a, _, _ in outer]
    gap = max(range(len(angs)), key=lambda i: (angs[i] - angs[i - 1]) % (2 * math.pi))
    outer = outer[gap:] + outer[:gap]
    p = [(x, y) for _, x, y in outer][::4] + [(outer[-1][1], outer[-1][2])]
    # inner arc from end back to start, the part inside the outer disc
    ex, ey = p[-1]
    sx, sy = p[0]
    a0 = math.atan2(ey - iy, ex - ix)
    a1 = math.atan2(sy - iy, sx - ix)
    # walk inner circle the short way that stays inside the outer disc
    best = None
    for direction in (1, -1):
        span = (a1 - a0) * direction % (2 * math.pi)
        mid = a0 + direction * span / 2
        mx, my = ix + r * math.cos(mid), iy + r * math.sin(mid)
        inside = (mx - cx) ** 2 + (my - cy) ** 2 < R * R
        if inside:
            best = (direction, span)
    direction, span = best
    steps = 40
    for i in range(1, steps):
        a = a0 + direction * span * i / steps
        p.append((ix + r * math.cos(a), iy + r * math.sin(a)))
    return poly_path(p)


def rrect(x, y, w, h, r, fill, extra=""):
    return f'<rect x="{f(x)}" y="{f(y)}" width="{f(w)}" height="{f(h)}" rx="{f(r)}" fill="{fill}"{extra}/>'


def circle(cx, cy, r, fill, extra=""):
    return f'<circle cx="{f(cx)}" cy="{f(cy)}" r="{f(r)}" fill="{fill}"{extra}/>'


def soft_shadow(x, y, w, h, r, color=BLUE_DEEP, layers=((0, 10, .05), (0, 5, .05), (0, 2, .05))):
    """Fake a blurred drop shadow with stacked translucent rounded rects
    (flutter_svg has no filters)."""
    out = []
    for dx, dy, op in layers:
        g = dy * 0.6
        out.append(rrect(x - g + dx, y + dy - g * .4, w + 2 * g, h + g, r + g, color, f' opacity="{op}"'))
    return "".join(out)


def lin(id_, x1, y1, x2, y2, stops):
    s = "".join(
        f'<stop offset="{o}" stop-color="{c}"' + (f' stop-opacity="{a}"' if a is not None else "") + "/>"
        for o, c, *rest in stops
        for a in [rest[0] if rest else None]
    )
    return f'<linearGradient id="{id_}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" gradientUnits="userSpaceOnUse">{s}</linearGradient>'


def rad(id_, cx, cy, r, stops):
    s = "".join(
        f'<stop offset="{o}" stop-color="{c}"' + (f' stop-opacity="{a}"' if a is not None else "") + "/>"
        for o, c, *rest in stops
        for a in [rest[0] if rest else None]
    )
    return f'<radialGradient id="{id_}" cx="{cx}" cy="{cy}" r="{r}" gradientUnits="userSpaceOnUse">{s}</radialGradient>'


# ── The shared arch frame ───────────────────────────────────────────────────
AX0, AX1, ATOP, ASPRING, ABOT = 92, 508, 92, 300, 690


def frame_defs(p):
    return (
        lin(f"{p}gold", 0, 0, 600, 720, [(0, GOLD_HI), (.5, GOLD), (1, "#A87C1E")])
        + lin(f"{p}goldv", 0, 0, 0, 720, [(0, "#EBC673"), (1, GOLD)])
        + f'<clipPath id="{p}clip"><path d="{arch_path(AX0, AX1, ATOP, ASPRING, ABOT)}"/></clipPath>'
    )


def frame_back(p):
    """Glow behind the arch, so it lifts off the blue."""
    return (
        rad(f"{p}halo", 300, 380, 330, [(0, "#FFFFFF", .16), (.6, "#FFFFFF", .05), (1, "#FFFFFF", 0)])
        + f'<ellipse cx="300" cy="400" rx="300" ry="330" fill="url(#{p}halo)"/>'
    )


def frame_front_parts(p):
    """The arch's gold work, by part (back to front) — so the connect slide's
    entrance can draw the trims itself and bring the rest in one by one."""
    top = ATOP - 38
    return {
        # double gold trim
        "trims": (
            f'<path d="{arch_path(AX0-14, AX1+14, ATOP-22, ASPRING, ABOT)}" fill="none" stroke="url(#{p}gold)" stroke-width="3"/>'
            + f'<path d="{arch_path(AX0-26, AX1+26, ATOP-38, ASPRING, ABOT)}" fill="none" stroke="{GOLD_HI}" stroke-opacity=".38" stroke-width="1.2"/>'
            + f'<path d="{arch_path(AX0, AX1, ATOP, ASPRING, ABOT)}" fill="none" stroke="url(#{p}gold)" stroke-width="1.6"/>'
        ),
        # small studs where the trim springs
        "studs": "".join(circle(x, ASPRING, 4.5, f"url(#{p}gold)") for x in (AX0 - 14, AX1 + 14)),
        # finial: stem, bulbs and crescent
        "finial": (
            rrect(298.5, top - 30, 3, 32, 1.5, f"url(#{p}goldv)")
            + circle(300, top - 6, 5.5, f"url(#{p}goldv)")
            + circle(300, top - 19, 3.8, f"url(#{p}goldv)")
            + f'<path d="{crescent(300, top - 42, 11, 9.4, 4.6, -3.2)}" fill="url(#{p}goldv)"/>'
        ),
        "sill": (
            rrect(AX0 - 36, ABOT, (AX1 - AX0) + 72, 12, 6, f"url(#{p}gold)")
            + rrect(AX0 - 20, ABOT + 14, (AX1 - AX0) + 40, 5, 2.5, GOLD, ' opacity=".45"')
        ),
    }


def frame_front(p):
    return "".join(frame_front_parts(p).values())


def floaters(p, items):
    """Ornaments drifting outside the arch: (kind, x, y, size, opacity)."""
    out = []
    for kind, x, y, s, op in items:
        if kind == "star":
            out.append(f'<path d="{star8(x, y, s)}" fill="url(#{p}gold)" opacity="{op}"/>')
        elif kind == "spark":
            out.append(f'<path d="{sparkle(x, y, s)}" fill="#FFFFFF" opacity="{op}"/>')
        elif kind == "dot":
            out.append(circle(x, y, s, "#FFFFFF", f' opacity="{op}"'))
        elif kind == "gdot":
            out.append(circle(x, y, s, GOLD_HI, f' opacity="{op}"'))
    return "".join(out)


DEFAULT_FLOAT = [
    ("star", 46, 212, 9, .9), ("spark", 560, 150, 9, .85), ("dot", 548, 420, 2.6, .55),
    ("gdot", 36, 470, 3, .7), ("spark", 40, 600, 6, .5), ("star", 566, 560, 6, .75),
    ("dot", 70, 120, 2, .5), ("dot", 530, 250, 1.8, .45),
]


def _cream_at(y):
    """The cream interior gradient's colour at height y."""
    t = max(0.0, min(1.0, (y - ATOP) / (ABOT - ATOP)))
    a = [int(CREAM_HI[i:i + 2], 16) for i in (1, 3, 5)]
    b = [int(CREAM_LO[i:i + 2], 16) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(x + (z - x) * t):02X}" for x, z in zip(a, b))


def cream_ground(p, pattern=True):
    """Warm cream interior with a faint khatam lattice at the top."""
    out = [
        lin(f"{p}cream", 0, ATOP, 0, ABOT, [(0, CREAM_HI), (1, CREAM_LO)]) +
        # Ends in the base gradient's own colour at y=380, or its edge shows as a band.
        lin(f"{p}fade", 0, ATOP, 0, 380, [(0, CREAM_HI, 0), (1, _cream_at(380), 1)]),
    ]
    body = [f'<rect x="0" y="0" width="{W}" height="{H}" fill="url(#{p}cream)"/>']
    if pattern:
        lat = []
        s = 56
        for j in range(0, 7):
            for i in range(0, 12):
                x = 20 + i * s + (s / 2 if j % 2 else 0)
                y = ATOP - 10 + j * s * .5
                lat.append(star8i(x, y, 16))
        body.append(f'<path d="{"".join(lat)}" stroke="{LINE}" stroke-width="1.2"/>')
        body.append(f'<rect x="0" y="{ATOP}" width="{W}" height="{380-ATOP}" fill="url(#{p}fade)"/>')
    return "".join(out), "".join(body)


def svg(content, defs, w=W, h=H):
    return (
        f'<svg width="{w}" height="{h}" viewBox="0 0 {w} {h}" fill="none" xmlns="http://www.w3.org/2000/svg">'
        f"<defs>{defs}</defs>{content}</svg>\n"
    )


def compose(p, inner_defs, inner, floats=DEFAULT_FLOAT):
    if isinstance(inner_defs, tuple):
        inner_defs = "".join(inner_defs)
    defs = frame_defs(p) + inner_defs
    content = (
        frame_back(p)
        + floaters(p, floats)
        + f'<g clip-path="url(#{p}clip)">{inner}</g>'
        + frame_front(p)
    )
    return svg(content, defs)


# ═══ 1. Welcome — Fajr over the city ═══════════════════════════════════════
def welcome(p="w"):
    defs = (
        lin(f"{p}sky", 0, ATOP, 0, ABOT, [
            (0, "#0E1C55"), (.34, "#1C3CA6"), (.58, "#4F62C6"), (.74, "#A58BC0"),
            (.86, "#E7AC82"), (1, "#F6D08F")]),
        rad(f"{p}moonglow", 392, 196, 70, [(0, "#FFF6DA", .35), (1, "#FFF6DA", 0)]),
        rad(f"{p}lamp", 300, 214, 120, [(0, "#FFD47A", .42), (.45, "#FFD47A", .12), (1, "#FFD47A", 0)]),
        rad(f"{p}sun", 300, 700, 260, [(0, "#FFE7B0", .85), (1, "#FFE7B0", 0)]),
        lin(f"{p}far", 0, 540, 0, 700, [(0, "#3C4FAE"), (1, "#5A5FA8")]),
        lin(f"{p}near", 0, 420, 0, 700, [(0, "#1A2F7A"), (1, "#132561")]),
        lin(f"{p}lantern", 270, 160, 330, 260, [(0, GOLD_HI), (1, "#A87C1E")]),
    )
    s = []
    s.append(f'<rect width="{W}" height="{H}" fill="url(#{p}sky)"/>')
    s.append(f'<ellipse cx="300" cy="700" rx="300" ry="180" fill="url(#{p}sun)"/>')
    # stars
    for x, y, r, op in [(150, 170, 1.6, .9), (190, 128, 1.1, .7), (250, 200, 1.3, .6), (460, 140, 1.4, .8),
                        (430, 280, 1.1, .6), (170, 300, 1.2, .55), (480, 330, 1.0, .5), (130, 380, 1, .4),
                        (220, 260, 0.9, .5), (360, 120, 1.2, .7)]:
        s.append(circle(x, y, r, "#FFFFFF", f' opacity="{op}"'))
    for x, y, sz, op in [(176, 220, 6, .9), (448, 236, 5, .75), (232, 150, 4, .7)]:
        s.append(f'<path d="{sparkle(x, y, sz)}" fill="#FFFFFF" opacity="{op}"/>')
    # moon
    s.append(circle(392, 196, 70, f"url(#{p}moonglow)"))
    s.append(f'<path d="{crescent(392, 196, 27, 23, 11, -8)}" fill="#FFF3D1"/>')
    # far skyline
    far = ("M60 700 V610 H120 V590 Q140 562 160 590 V620 H196 V580 H204 V560 L208 548 L212 560 V580 H220 V640 "
           "H380 V600 Q404 566 428 600 V620 H452 V586 H458 V566 L462 554 L466 566 V586 H472 V630 H540 V700 Z")
    s.append(f'<path d="{far}" fill="url(#{p}far)" opacity=".75"/>')
    # near skyline: central mosque, two minarets, flanking domes
    near = []
    near.append("M206 700 V568 H394 V700 Z")                     # prayer hall
    near.append("M236 568 V530 H364 V568 Z")                      # drum
    near.append("M228 532 C228 478 266 452 300 418 C334 452 372 478 372 532 Z")  # dome
    near.append("M298 418 V392 H302 V418 Z")                      # dome spire
    for mx in (166, 434):                                         # minarets
        near.append(f"M{mx-11} 700 V452 H{mx+11} V700 Z")
        near.append(f"M{mx-17} 458 H{mx+17} V466 H{mx-17} Z")
        near.append(f"M{mx-8} 452 V392 H{mx+8} V452 Z")
        near.append(f"M{mx-13} 396 H{mx+13} V402 H{mx-13} Z")
        near.append(f"M{mx-9} 392 L{mx} 350 L{mx+9} 392 Z")
    near.append("M92 700 V614 H150 V700 Z M96 616 C96 588 112 576 121 566 C130 576 146 588 146 616 Z")
    near.append("M450 700 V614 H508 V700 Z M454 616 C454 588 470 576 479 566 C488 576 504 588 504 616 Z")
    s.append(f'<path d="{" ".join(near)}" fill="url(#{p}near)"/>')
    s.append(f'<path d="{crescent(300, 382, 8, 6.8, 3.2, -2.4)}" fill="{GOLD_HI}"/>')
    for mx in (166, 434):
        s.append(circle(mx, 346, 2.2, GOLD_HI))
    # glowing arched windows
    def win(x, y, w, h):
        return arch_path(x, x + w, y, y + h * .38, y + h, k=.6, adx=.2, ady=.12)
    wins = [win(x, 600, 18, 40) for x in (232, 262, 320, 350)] + [win(290, 590, 20, 62)]
    wins += [win(112, 640, 14, 30), win(472, 640, 14, 30), win(160, 480, 12, 22), win(428, 480, 12, 22)]
    s.append(f'<path d="{" ".join(wins)}" fill="#F7C873"/>')
    s.append(f'<path d="{" ".join(wins)}" fill="#FFE6A8" opacity=".55" transform="translate(0 -2)"/>')
    # hanging lantern
    s.append(f'<line x1="300" y1="{ATOP}" x2="300" y2="168" stroke="{GOLD_HI}" stroke-width="1.6"/>')
    s.append(circle(300, 214, 120, f"url(#{p}lamp)"))
    lantern = ("M300 166 L312 176 H288 Z "
               "M284 178 H316 L322 190 H278 Z "
               "M278 192 H322 L318 240 H282 Z "
               "M282 242 H318 L300 262 Z")
    s.append(f'<path d="{lantern}" fill="url(#{p}lantern)"/>')
    s.append(f'<path d="M286 196 H314 L311 236 H289 Z" fill="#FFE29A"/>')
    s.append(f'<path d="{star8(300, 216, 9)}" fill="#F2B84B" opacity=".9"/>')
    s.append(circle(300, 266, 3, GOLD_HI))
    return compose(p, defs, "".join(s))


# ═══ 2. Clarity — every account, sorted ════════════════════════════════════
def glyph(kind, cx, cy, color):
    if kind == "bag":
        return (f'<path d="M{cx-9} {cy-4} H{cx+9} L{cx+7} {cy+10} H{cx-7} Z" fill="{color}"/>'
                f'<path d="M{cx-4.5} {cy-4} V{cy-7} Q{cx} {cy-13} {cx+4.5} {cy-7} V{cy-4}" stroke="{color}" stroke-width="2.4" fill="none" stroke-linecap="round"/>')
    if kind == "home":
        return f'<path d="M{cx} {cy-11} L{cx+11} {cy-1} H{cx+7} V{cy+10} H{cx+2} V{cy+3} H{cx-2} V{cy+10} H{cx-7} V{cy-1} H{cx-11} Z" fill="{color}"/>'
    if kind == "cup":
        return (f'<path d="M{cx-9} {cy-7} H{cx+6} V{cy+3} Q{cx+6} {cy+10} {cx-1.5} {cy+10} Q{cx-9} {cy+10} {cx-9} {cy+3} Z" fill="{color}"/>'
                f'<path d="M{cx+6} {cy-3} Q{cx+12} {cy-3} {cx+12} {cy+1} Q{cx+12} {cy+5} {cx+6} {cy+5}" stroke="{color}" stroke-width="2.4" fill="none"/>')
    if kind == "heart":
        return f'<path d="M{cx} {cy+10} C{cx-14} {cy+1} {cx-12} {cy-11} {cx-5} {cy-10} C{cx-2} {cy-10} {cx} {cy-7} {cx} {cy-5} C{cx} {cy-7} {cx+2} {cy-10} {cx+5} {cy-10} C{cx+12} {cy-11} {cx+14} {cy+1} {cx} {cy+10} Z" fill="{color}"/>'
    return ""


def bank_card(x, y, w, h, angle, fill_id, accent, p, dark=False):
    cx, cy = x + w / 2, y + h / 2
    g = [f'<g transform="rotate({angle} {f(cx)} {f(cy)})">']
    g.append(soft_shadow(x, y, w, h, 16, layers=((0, 12, .07), (0, 5, .06))))
    g.append(rrect(x, y, w, h, 16, f"url(#{fill_id})"))
    g.append(f'<circle cx="{f(x+w-34)}" cy="{f(y+30)}" r="40" fill="#FFFFFF" opacity=".08"/>')
    g.append(f'<circle cx="{f(x+w-6)}" cy="{f(y+h-6)}" r="56" fill="#FFFFFF" opacity=".06"/>')
    g.append(rrect(x + 18, y + 26, 30, 22, 5, accent))
    g.append(f'<path d="M{f(x+18)} {f(y+37)} H{f(x+48)} M{f(x+33)} {f(y+26)} V{f(y+48)}" stroke="#000" stroke-opacity=".15" stroke-width="1"/>')
    txt = "#FFFFFF"
    for i in range(4):
        g.append(rrect(x + 18 + i * 36, y + h - 40, 28, 7, 3.5, txt, ' opacity=".55"'))
    g.append(rrect(x + 18, y + h - 22, 64, 6, 3, txt, ' opacity=".35"'))
    g.append(circle(x + w - 40, y + h - 26, 9, txt, ' opacity=".55"'))
    g.append(circle(x + w - 28, y + h - 26, 9, txt, ' opacity=".35"'))
    g.append("</g>")
    return "".join(g)


def clarity(p="c"):
    gd, ground = cream_ground(p)
    defs = gd + (
        lin(f"{p}c1", 0, 0, 220, 140, [(0, "#3B6FF0"), (1, BLUE_DEEP)])
        + lin(f"{p}c2", 0, 0, 220, 140, [(0, "#E7BE5F"), (1, "#A9801F")])
        + lin(f"{p}c3", 0, 0, 220, 140, [(0, "#24345E"), (1, MIDNIGHT)])
        + lin(f"{p}flow", 0, 250, 0, 330, [(0, BLUE, .0), (1, BLUE, .5)])
    )
    s = [ground]
    # three cards fanned, sliding into the ledger
    s.append(bank_card(118, 168, 214, 134, -14, f"{p}c3", GOLD_HI, p))
    s.append(bank_card(262, 150, 214, 134, 11, f"{p}c2", "#FFF1C9", p))
    s.append(bank_card(192, 196, 214, 134, -2, f"{p}c1", GOLD_HI, p))
    # ledger card
    lx, ly, lw, lh = 132, 312, 336, 352
    s.append(soft_shadow(lx, ly, lw, lh, 26, layers=((0, 18, .05), (0, 8, .05), (0, 3, .05))))
    s.append(rrect(lx, ly, lw, lh, 26, "#FFFFFF"))
    # header
    s.append(rrect(lx + 24, ly + 26, 96, 10, 5, INK, ' opacity=".82"'))
    s.append(rrect(lx + 24, ly + 44, 58, 7, 3.5, INK3, ' opacity=".6"'))
    s.append(rrect(lx + lw - 92, ly + 24, 68, 26, 13, BLUE_50))
    s.append(rrect(lx + lw - 80, ly + 33, 44, 8, 4, BLUE, ' opacity=".7"'))
    rows = [
        ("bag", GREEN, GREEN_50, 104, 70),
        ("home", BLUE, BLUE_50, 86, 82),
        ("cup", "#D97706", "#FEF3C7", 118, 54),
        ("heart", GOLD, GOLD_LIGHT, 96, 62),
    ]
    for i, (g, col, bg, tw, aw) in enumerate(rows):
        ry = ly + 80 + i * 66
        if i:
            s.append(f'<line x1="{lx+76}" y1="{ry-8}" x2="{lx+lw-24}" y2="{ry-8}" stroke="{MUTED}" stroke-width="1.2"/>')
        s.append(circle(lx + 46, ry + 22, 22, bg))
        s.append(glyph(g, lx + 46, ry + 22, col))
        s.append(rrect(lx + 80, ry + 10, tw, 9, 4.5, INK, ' opacity=".78"'))
        s.append(rrect(lx + 80, ry + 27, 22, 14, 7, bg))
        s.append(circle(lx + 87, ry + 34, 3, col))
        s.append(rrect(lx + 106, ry + 30, 44, 7, 3.5, INK3, ' opacity=".55"'))
        s.append(rrect(lx + lw - 24 - aw, ry + 12, aw, 9, 4.5, GREEN if i == 3 else INK, ' opacity=".8"' if i != 3 else ' opacity=".0"'))
        if i == 3:
            s.append(rrect(lx + lw - 24 - aw, ry + 12, aw, 9, 4.5, GOLD))
    # auto-sort sparkle badge on the ledger corner
    s.append(circle(lx + lw - 6, ly + 2, 24, BLUE))
    s.append(circle(lx + lw - 6, ly + 2, 24, "none", f' stroke="#FFFFFF" stroke-width="3"'))
    s.append(f'<path d="{sparkle(lx+lw-9, ly+5, 11)}" fill="#FFFFFF"/>')
    s.append(f'<path d="{sparkle(lx+lw+4, ly-8, 5)}" fill="{GOLD_HI}"/>')
    return compose(p, defs, "".join(s))


# ═══ 3. Intention — budgets as an arcade, a goal you can reach ═════════════
def kaaba(cx, cy, s):
    """Small isometric cube with the gold kiswah band."""
    a = s * .5
    top = [(cx, cy - a), (cx + a, cy - a * .5), (cx, cy), (cx - a, cy - a * .5)]
    left = [(cx - a, cy - a * .5), (cx, cy), (cx, cy + a), (cx - a, cy + a * .5)]
    right = [(cx, cy), (cx + a, cy - a * .5), (cx + a, cy + a * .5), (cx, cy + a)]
    bl = [(cx - a, cy - a * .22), (cx, cy + a * .28), (cx, cy + a * .4), (cx - a, cy - a * .1)]
    br = [(cx, cy + a * .28), (cx + a, cy - a * .22), (cx + a, cy - a * .1), (cx, cy + a * .4)]
    door = [(cx + a * .55, cy + a * .05), (cx + a * .75, cy - a * .05), (cx + a * .75, cy + a * .35), (cx + a * .55, cy + a * .45)]
    return (f'<path d="{poly_path(top)}" fill="#3A3633"/>'
            f'<path d="{poly_path(left)}" fill="{INK}"/>'
            f'<path d="{poly_path(right)}" fill="#2A2725"/>'
            f'<path d="{poly_path(bl)}" fill="{GOLD_HI}"/>'
            f'<path d="{poly_path(br)}" fill="{GOLD}"/>'
            f'<path d="{poly_path(door)}" fill="{GOLD}" opacity=".85"/>')


def intention(p="i"):
    gd, ground = cream_ground(p)
    defs = gd + (
        lin(f"{p}ring", 200, 150, 400, 350, [(0, "#3B6FF0"), (1, BLUE_DEEP)])
        + lin(f"{p}bfill", 0, 470, 0, 660, [(0, "#4C7BF2"), (1, BLUE)])
        + lin(f"{p}gfill", 0, 470, 0, 660, [(0, "#2BB389"), (1, GREEN)])
        + lin(f"{p}ofill", 0, 470, 0, 660, [(0, GOLD_HI), (1, GOLD)])
        + rad(f"{p}disc", 300, 236, 80, [(0, "#FFFFFF"), (1, "#FBF6EC")])
    )
    s = [ground]
    # goal ring
    gx, gy, R = 300, 236, 88
    s.append(soft_shadow(gx - 72, gy - 72, 144, 144, 72, layers=((0, 10, .05), (0, 4, .05))))
    s.append(circle(gx, gy, 72, f"url(#{p}disc)"))
    s.append(circle(gx, gy, R, "none", f' stroke="{LINE}" stroke-width="16"'))
    circ = 2 * math.pi * R
    s.append(circle(gx, gy, R, "none",
                    f' stroke="url(#{p}ring)" stroke-width="16" stroke-linecap="round" '
                    f'stroke-dasharray="{f(circ*.68)} {f(circ)}" transform="rotate(-90 {gx} {gy})"'))
    ang = math.radians(-90 + 360 * .68)
    ex, ey = gx + R * math.cos(ang), gy + R * math.sin(ang)
    s.append(circle(ex, ey, 13, "#FFFFFF"))
    s.append(circle(ex, ey, 9, GOLD))
    s.append(f'<path d="{star8(ex, ey, 6)}" fill="#FFFFFF"/>')
    s.append(kaaba(gx, gy + 4, 64))
    # tick marks around ring
    for i in range(24):
        a = math.radians(i * 15)
        r1, r2 = R + 14, R + (20 if i % 6 == 0 else 17)
        s.append(f'<line x1="{f(gx+r1*math.cos(a))}" y1="{f(gy+r1*math.sin(a))}" x2="{f(gx+r2*math.cos(a))}" y2="{f(gy+r2*math.sin(a))}" stroke="{LINE_DK}" stroke-width="1.6" stroke-linecap="round"/>')
    # arcade of budgets
    n, aw, gap = 4, 70, 18
    total = n * aw + (n - 1) * gap
    x0 = 300 - total / 2
    top, spring, bot = 410, 452, 640
    levels = [(.56, "bfill"), (.80, "bfill"), (.36, "gfill"), (.94, "ofill")]
    s.append(rrect(x0 - 26, top - 30, total + 52, 12, 6, LINE))  # lintel
    for i in range(n):
        ax = x0 + i * (aw + gap)
        path = arch_path(ax, ax + aw, top, spring, bot, k=.6, adx=.17, ady=.1)
        s.append(f'<clipPath id="{p}a{i}"><path d="{path}"/></clipPath>')
        s.append(f'<path d="{path}" fill="#F3EBDD"/>')
        lvl, fid = levels[i]
        hgt = (bot - top) * lvl
        s.append(f'<g clip-path="url(#{p}a{i})"><rect x="{f(ax)}" y="{f(bot-hgt)}" width="{aw}" height="{f(hgt)}" fill="url(#{p}{fid})"/>'
                 f'<rect x="{f(ax)}" y="{f(bot-hgt)}" width="{aw}" height="5" fill="#FFFFFF" opacity=".35"/></g>')
        s.append(f'<path d="{path}" fill="none" stroke="{LINE_DK}" stroke-width="2"/>')
    # pillars between arches + plinth
    for i in range(n + 1):
        px = x0 - gap / 2 + i * (aw + gap) - 4
        s.append(rrect(px, top - 18, 8, bot - top + 18, 4, LINE))
        s.append(rrect(px - 4, top - 20, 16, 8, 3, LINE_DK))
    s.append(rrect(x0 - 30, bot, total + 60, 14, 7, LINE_DK))
    return compose(p, defs, "".join(s))


# ═══ 4. Giving — a grain that grows seven ears (Al-Baqarah 2:261) ══════════
def ear(bx, by, angle_deg, length, p):
    """One ear of wheat: grains alternate along a stem, with fine awns."""
    a = math.radians(angle_deg)
    ux, uy = math.sin(a), -math.cos(a)       # along the ear
    nx, ny = math.cos(a), math.sin(a)        # across
    out = []
    pairs = 6
    for k in range(pairs, -1, -1):
        t = 0.08 + k / pairs * .78
        for side in (-1, 1):
            if k == pairs and side == 1:
                continue
            off = 5.4 * side * (1 - t * .25)
            gx = bx + ux * length * t + nx * off
            gy = by + uy * length * t + ny * off
            rot = angle_deg + side * 24
            sz = 1 - t * .35
            out.append(f'<ellipse cx="{f(gx)}" cy="{f(gy)}" rx="{f(5.6*sz)}" ry="{f(11*sz)}" transform="rotate({f(rot)} {f(gx)} {f(gy)})" fill="url(#{p}grain)"/>')
            ax2 = gx + math.sin(math.radians(rot)) * 26 * sz
            ay2 = gy - math.cos(math.radians(rot)) * 26 * sz
            out.append(f'<line x1="{f(gx)}" y1="{f(gy)}" x2="{f(ax2)}" y2="{f(ay2)}" stroke="{GOLD}" stroke-width="1" stroke-opacity=".7"/>')
    tx, ty = bx + ux * length * .98, by + uy * length * .98
    out.append(f'<ellipse cx="{f(tx)}" cy="{f(ty)}" rx="4.2" ry="9" transform="rotate({f(angle_deg)} {f(tx)} {f(ty)})" fill="url(#{p}grain)"/>')
    out.append(f'<line x1="{f(tx)}" y1="{f(ty)}" x2="{f(tx+ux*30)}" y2="{f(ty+uy*30)}" stroke="{GOLD}" stroke-width="1" stroke-opacity=".7"/>')
    return "".join(out)


def giving(p="g"):
    gd, ground = cream_ground(p)
    defs = gd + (
        lin(f"{p}grain", 0, 120, 0, 420, [(0, "#F0CC74"), (1, "#C4962A")])
        + lin(f"{p}stem", 0, 260, 0, 620, [(0, "#D9B45A"), (1, "#8E9F52")])
        + lin(f"{p}leaf", 0, 380, 0, 640, [(0, "#9CC39B"), (1, SAGE_DK)])
        + lin(f"{p}soil", 0, 590, 0, 700, [(0, "#E6D4B0"), (1, "#D2BC92")])
        + lin(f"{p}coin", 270, 560, 330, 640, [(0, "#F2D07E"), (1, "#B58A23")])
        + rad(f"{p}glow", 300, 330, 230, [(0, "#FFF3CF", .9), (1, "#FFF3CF", 0)])
    )
    s = [ground]
    s.append(circle(300, 330, 230, f"url(#{p}glow)"))
    seed = (300, 604)
    # seven stalks fanning out of one seed
    ears = []
    for i, ang in enumerate([-40, -27, -13, 0, 13, 27, 40]):
        L = [196, 240, 272, 290, 272, 240, 196][i]
        a = math.radians(ang)
        tipx = seed[0] + math.sin(a) * L
        tipy = seed[1] - math.cos(a) * L
        ca = math.radians(ang * .35)
        cx_ = seed[0] + math.sin(ca) * L * .55
        cy_ = seed[1] - math.cos(ca) * L * .55
        s.append(f'<path d="M{seed[0]} {seed[1]} Q{f(cx_)} {f(cy_)} {f(tipx)} {f(tipy)}" stroke="url(#{p}stem)" stroke-width="3.2" stroke-linecap="round" fill="none"/>')
        ears.append(ear(tipx, tipy, ang * 1.15, 100, p))
    # leaves: broad, gently curved blades
    for side in (-1, 1):
        for (l, w_, r) in [(170, 20, 22), (120, 16, 48), (84, 12, 70)]:
            rr = r * side
            a = math.radians(rr)
            lx, ly = seed
            ex, ey = lx + math.sin(a) * l, ly - math.cos(a) * l
            mx, my = (lx + ex) / 2, (ly + ey) / 2
            nx, ny = math.cos(a) * w_ * side, math.sin(a) * w_ * side
            s.append(f'<path d="M{lx} {ly} Q{f(mx-nx)} {f(my-ny)} {f(ex)} {f(ey)} Q{f(mx+nx*.5)} {f(my+ny*.5)} {lx} {ly} Z" fill="url(#{p}leaf)" opacity=".92"/>')
    s.append("".join(ears))
    # soil mound
    s.append(f'<path d="M60 720 V640 Q180 584 300 588 Q420 584 540 640 V720 Z" fill="url(#{p}soil)"/>')
    s.append(f'<path d="M150 628 Q300 604 450 628" stroke="#C9B183" stroke-width="2" stroke-linecap="round" fill="none" opacity=".6"/>')
    # coin-seed half buried
    s.append(f'<ellipse cx="300" cy="612" rx="40" ry="12" fill="#BFA474" opacity=".5"/>')
    s.append(circle(300, 600, 32, f"url(#{p}coin)"))
    s.append(circle(300, 600, 25, "none", f' stroke="#FFF1C9" stroke-opacity=".7" stroke-width="2"'))
    s.append(f'<path d="{star8(300, 600, 12)}" fill="#FFF1C9" opacity=".85"/>')
    s.append(f'<path d="M262 614 Q300 630 338 614 V640 H262 Z" fill="url(#{p}soil)"/>')
    # round-up coins dropping in
    for (x, y, r, op) in [(438, 566, 12, 1), (462, 530, 9, .85), (480, 500, 6, .65)]:
        s.append(circle(x, y, r, f"url(#{p}coin)", f' opacity="{op}"'))
        s.append(circle(x, y, r * .62, "none", f' stroke="#FFF1C9" stroke-opacity=".7" stroke-width="1.4" opacity="{op}"'))
    s.append(f'<path d="M424 580 Q400 596 352 602" stroke="{GOLD}" stroke-width="2" stroke-dasharray="2 6" stroke-linecap="round" fill="none" opacity=".7"/>')
    return compose(p, defs, "".join(s))


# ═══ 5. Zakat — the balanced mizan ═════════════════════════════════════════
def coin_stack(cx, base, n, p, rx=17):
    out = []
    for i in range(n):
        y = base - i * 7
        out.append(f'<ellipse cx="{f(cx)}" cy="{f(y+2)}" rx="{rx}" ry="5.5" fill="#A87C1E"/>')
        out.append(f'<ellipse cx="{f(cx)}" cy="{f(y)}" rx="{rx}" ry="5.5" fill="url(#{p}coin)"/>')
    out.append(f'<ellipse cx="{f(cx)}" cy="{f(base-(n-1)*7)}" rx="{rx*.55}" ry="2.6" fill="none" stroke="#FFF1C9" stroke-opacity=".75" stroke-width="1.2"/>')
    return "".join(out)


def gold_bar(x, y, w, p):
    h = 16
    return (f'<path d="M{f(x+6)} {f(y)} H{f(x+w-6)} L{f(x+w)} {f(y+h)} H{f(x)} Z" fill="url(#{p}coin)"/>'
            f'<path d="M{f(x+6)} {f(y)} H{f(x+w-6)} L{f(x+w-9)} {f(y+5)} H{f(x+9)} Z" fill="#FFF1C9" opacity=".55"/>')


def zakat(p="z"):
    gd, ground = cream_ground(p)
    defs = gd + (
        lin(f"{p}coin", 0, 300, 0, 460, [(0, "#F2D07E"), (1, "#B58A23")])
        + lin(f"{p}brass", 100, 0, 500, 0, [(0, "#B58A23"), (.5, GOLD_HI), (1, "#B58A23")])
        + lin(f"{p}post", 290, 0, 310, 0, [(0, "#B58A23"), (.5, "#F0CC74"), (1, "#B58A23")])
        + rad(f"{p}med", 300, 330, 210, [(0, "#FFFFFF"), (1, "#FBF3E2")])
    )
    s = [ground]
    # medallion: khatam star behind the scale
    s.append(f'<path d="{star8(300, 340, 196, 22.5)}" fill="url(#{p}med)" stroke="{GOLD}" stroke-opacity=".55" stroke-width="2"/>')
    s.append(f'<path d="{star8(300, 340, 174, 22.5)}" fill="none" stroke="{GOLD}" stroke-opacity=".25" stroke-width="1.2"/>')
    s.append(circle(300, 340, 126, "none", f' stroke="{GOLD}" stroke-opacity=".22" stroke-width="1.2" stroke-dasharray="3 6"'))
    # base & post
    s.append(f'<path d="M232 612 H368 L352 586 H248 Z" fill="url(#{p}brass)"/>')
    s.append(rrect(214, 610, 172, 14, 7, "#A87C1E"))
    s.append(rrect(292, 262, 16, 330, 8, f"url(#{p}post)"))
    # beam (level — the scale is balanced)
    bx0, bx1, by = 166, 434, 270
    s.append(rrect(bx0, by - 6, bx1 - bx0, 12, 6, f"url(#{p}brass)"))
    s.append(circle(300, by - 2, 16, f"url(#{p}brass)"))
    s.append(f'<path d="{star8(300, by-2, 9)}" fill="#FFF1C9"/>')
    s.append(f'<path d="M300 232 L310 248 L300 256 L290 248 Z" fill="url(#{p}brass)"/>')
    for x in (bx0, bx1):
        s.append(circle(x, by, 8, f"url(#{p}brass)"))
    # pans
    py = 430
    for x in (bx0, bx1):
        s.append(f'<path d="M{x} {by+6} L{x-50} {py} M{x} {by+6} L{x+50} {py} M{x} {by+6} L{x} {py-4}" stroke="{GOLD}" stroke-width="1.6" stroke-opacity=".9"/>')
        s.append(f'<path d="M{x-62} {py} H{x+62} Q{x+52} {py+32} {x} {py+32} Q{x-52} {py+32} {x-62} {py} Z" fill="url(#{p}brass)"/>')
        s.append(f'<ellipse cx="{x}" cy="{py}" rx="62" ry="6" fill="#F6E2A6"/>')
    # left pan: coin stacks (cash & savings) — right pan: gold bars
    L = bx0
    s.append(coin_stack(L - 28, py - 4, 4, p))
    s.append(coin_stack(L + 6, py - 4, 6, p))
    s.append(coin_stack(L + 34, py - 4, 3, p, rx=13))
    R_ = bx1
    s.append(gold_bar(R_ - 46, py - 20, 56, p))
    s.append(gold_bar(R_ + 2, py - 20, 44, p))
    s.append(gold_bar(R_ - 24, py - 38, 52, p))
    s.append(f'<path d="{sparkle(R_+34, py-56, 9)}" fill="{GOLD_HI}"/>')
    s.append(f'<path d="{sparkle(L-48, py-46, 6)}" fill="{GOLD_HI}"/>')
    # floor line
    s.append(f'<path d="M120 640 H480" stroke="{LINE_DK}" stroke-width="2" stroke-linecap="round"/>')
    return compose(p, defs, "".join(s))



# ═══ 6. Connect — a bank, joined to Nafia by a guarded golden thread ═══════
def connect_parts(p="k"):
    """The connect slide's art by layer, back to front: (defs, {layer: svg}).
    [connect] stacks them as one picture; [connect_layers] writes them as
    separate files for the subscribe → connect transition."""
    gd, ground = cream_ground(p)
    defs = gd + (
        lin(f"{p}pillar", 0, 0, 30, 0, [(0, "#3B6FF0"), (1, BLUE)])
        + lin(f"{p}roof", 0, 150, 0, 236, [(0, "#2A4BB0"), (1, BLUE_DEEP)])
        + lin(f"{p}lock", 270, 380, 330, 440, [(0, "#F0CC74"), (1, "#A87C1E")])
        + rad(f"{p}glow", 300, 410, 120, [(0, "#FFF3CF", .95), (1, "#FFF3CF", 0)])
    )
    L = {"ground": [ground], "bank": [], "thread": [], "lock": [], "ledger": [], "tick": []}
    s = L["bank"]
    # ── the bank: pediment with a khatam medallion, five columns, stepped base
    s.append(f'<ellipse cx="300" cy="354" rx="156" ry="9" fill="{BLUE_DEEP}" opacity=".10"/>')
    s.append(f'<path d="M300 146 L420 214 H180 Z" fill="url(#{p}roof)"/>')
    s.append(f'<path d="M300 162 L392 208 H208 Z" fill="#FFFFFF" opacity=".08"/>')
    s.append(circle(300, 190, 15, CREAM_HI))
    s.append(f'<path d="{star8(300, 190, 10)}" fill="{GOLD}"/>')
    s.append(rrect(176, 214, 248, 18, 3, BLUE_DEEP))
    s.append(rrect(176, 214, 248, 4, 2, "#FFFFFF", ' opacity=".14"'))
    for i in range(5):
        cx = 200 + i * 50
        s.append(rrect(cx - 11, 238, 22, 82, 4, f"url(#{p}pillar)"))
        s.append(rrect(cx - 15, 234, 30, 6, 2, BLUE_DEEP))
        s.append(rrect(cx - 15, 318, 30, 6, 2, BLUE_DEEP))
    s.append(rrect(170, 324, 260, 14, 4, BLUE_DEEP))
    s.append(rrect(156, 338, 288, 14, 4, "#2A4BB0"))
    # ── the thread: bank to ledger, through the lock
    s = L["thread"]
    s.append(circle(300, 410, 120, f"url(#{p}glow)"))
    s.append(f'<path d="M300 356 V378 M300 442 V470" stroke="{GOLD}" stroke-width="3" stroke-linecap="round" stroke-dasharray="1 9"/>')
    for (y, r, op) in [(364, 3.2, .9), (456, 3.2, .9)]:
        s.append(circle(300, y, r, GOLD_HI, f' opacity="{op}"'))
    s = L["lock"]
    s.append(circle(300, 410, 34, "#FFFFFF"))
    s.append(circle(300, 410, 28, f"url(#{p}lock)"))
    s.append(f'<path d="M290 404 V398 Q290 388 300 388 Q310 388 310 398 V404" stroke="#FFFFFF" stroke-width="4" fill="none" stroke-linecap="round"/>')
    s.append(rrect(285, 403, 30, 22, 5, "#FFFFFF"))
    s.append(circle(300, 412, 3.2, GOLD))
    s.append(rrect(298.5, 413, 3, 6, 1.5, GOLD))
    for (x, y, sz, col) in [(352, 392, 8, GOLD_HI), (246, 432, 6, GOLD_HI), (360, 440, 4, BLUE)]:
        s.append(f'<path d="{sparkle(x, y, sz)}" fill="{col}"/>')
    # ── the ledger: Nafia, already filling with sorted rows
    s = L["ledger"]
    lx, ly, lw, lh = 150, 476, 300, 186
    s.append(soft_shadow(lx, ly, lw, lh, 24, layers=((0, 16, .05), (0, 7, .05), (0, 3, .05))))
    s.append(rrect(lx, ly, lw, lh, 24, "#FFFFFF"))
    s.append(rrect(lx + 22, ly + 22, 86, 9, 4.5, INK, ' opacity=".82"'))
    s.append(rrect(lx + 22, ly + 38, 52, 6, 3, INK3, ' opacity=".6"'))
    rows = [("bag", GREEN, GREEN_50, 92, 58), ("home", BLUE, BLUE_50, 74, 70), ("heart", GOLD, GOLD_LIGHT, 84, 50)]
    for i, (g, col, bg, tw, aw) in enumerate(rows):
        ry = ly + 64 + i * 40
        s.append(circle(lx + 40, ry + 14, 15, bg))
        s.append(f'<g transform="translate({f(lx + 40)} {f(ry + 14)}) scale(.7) translate({f(-(lx + 40))} {f(-(ry + 14))})">{glyph(g, lx + 40, ry + 14, col)}</g>')
        s.append(rrect(lx + 66, ry + 9, tw, 8, 4, INK, ' opacity=".75"'))
        s.append(rrect(lx + lw - 22 - aw, ry + 9, aw, 8, 4, GOLD if g == "heart" else INK, ' opacity=".78"'))
    # connected tick on the ledger's corner
    s = L["tick"]
    s.append(circle(lx + lw - 4, ly + 4, 20, GREEN))
    s.append(circle(lx + lw - 4, ly + 4, 20, "none", ' stroke="#FFFFFF" stroke-width="3"'))
    s.append(f'<path d="M{lx+lw-13} {ly+4} L{lx+lw-6} {ly+11} L{lx+lw+6} {ly-3}" stroke="#FFFFFF" stroke-width="3.6" fill="none" stroke-linecap="round" stroke-linejoin="round"/>')
    return defs, {k: "".join(v) for k, v in L.items()}


def connect(p="k"):
    defs, parts = connect_parts(p)
    return compose(p, defs, "".join(parts.values()))


def connect_layers(p="k"):
    """{connect_<layer>: svg} on the same 600×720 canvas, back to front:
    halo, floaters, interior, bank, thread, lock, ledger, tick, studs, finial,
    sill. The gold trims are not among them — the app draws those itself
    (`ConnectArch`), so they can be traced from the apex down. Each file
    carries only the gradients it uses."""
    import re
    defs, parts = connect_parts(p)
    defs = frame_defs(p) + defs
    front = frame_front_parts(p)
    clip = lambda body: f'<g clip-path="url(#{p}clip)">{body}</g>'
    layers = {
        "halo": frame_back(p),
        "floaters": floaters(p, DEFAULT_FLOAT),
        "interior": clip(parts["ground"]),
        **{k: clip(parts[k]) for k in ("bank", "thread", "lock", "ledger", "tick")},
        "studs": front["studs"], "finial": front["finial"], "sill": front["sill"],
    }
    out = {}
    for name, body in layers.items():
        used = set(re.findall(r"url\(#(\w+)\)", body))
        keep = "".join(m.group(0) for m in re.finditer(
            r'<(linearGradient|radialGradient|clipPath) id="(\w+)".*?</\1>', defs) if m.group(2) in used)
        out[f"connect_{name}"] = svg(body, keep)
    return out


# ═══ 7. Join — a doorway of light, lanterns either side, steps leading in ══
def lantern(p, cx, ty, k=0.62):
    """The welcome slide's lantern, scaled, hung from (cx, ty)."""
    paths = ("M300 166 L312 176 H288 Z M284 178 H316 L322 190 H278 Z "
             "M278 192 H322 L318 240 H282 Z M282 242 H318 L300 262 Z")
    return (
        f'<g transform="translate({cx} {ty}) scale({k}) translate(-300 -166)">'
        f'<circle cx="300" cy="214" r="110" fill="url(#{p}lamp)"/>'
        f'<line x1="300" y1="-200" x2="300" y2="168" stroke="{GOLD_HI}" stroke-width="2.4"/>'
        f'<path d="{paths}" fill="url(#{p}lantern)"/>'
        f'<path d="M286 196 H314 L311 236 H289 Z" fill="#FFE29A"/>'
        f'<path d="{star8(300, 216, 9)}" fill="#F2B84B" opacity=".9"/>'
        f'<circle cx="300" cy="266" r="3" fill="{GOLD_HI}"/></g>'
    )


def join(p="j"):
    gd, ground = cream_ground(p)
    dx0, dx1, dtop, dspring, dbot = 206, 394, 232, 372, 646
    door = arch_path(dx0, dx1, dtop, dspring, dbot)
    defs = gd + (
        lin(f"{p}sky", 0, dtop, 0, dbot, [
            (0, "#1C3CA6"), (.4, "#4F62C6"), (.62, "#A58BC0"), (.8, "#E7AC82"), (1, "#F6D08F")])
        + rad(f"{p}glow", 300, 440, 250, [(0, "#FFF3CF", .95), (1, "#FFF3CF", 0)])
        + rad(f"{p}sun", 300, 640, 120, [(0, "#FFE7B0", .95), (1, "#FFE7B0", 0)])
        + lin(f"{p}spill", 0, dbot, 0, 700, [(0, "#FFE7B0", .75), (1, "#FFE7B0", 0)])
        + lin(f"{p}lantern", 270, 160, 330, 260, [(0, GOLD_HI), (1, "#A87C1E")])
        + rad(f"{p}lamp", 300, 214, 110, [(0, "#FFD47A", .5), (.5, "#FFD47A", .14), (1, "#FFD47A", 0)])
        + f'<clipPath id="{p}dclip"><path d="{door}"/></clipPath>'
    )
    s = [ground]
    s.append(circle(300, 440, 250, f"url(#{p}glow)"))
    # light spilling out of the doorway across the steps
    s.append(f'<path d="M{dx0} {dbot} L{dx1} {dbot} L{dx1+70} 700 L{dx0-70} 700 Z" fill="url(#{p}spill)"/>')
    # the doorway: dawn beyond, a mosque on the horizon
    s.append(f'<path d="{door}" fill="url(#{p}sky)"/>')
    inner = []
    for x, y, r, op in [(250, 292, 1.5, .9), (338, 276, 1.3, .8), (276, 334, 1.1, .6), (352, 346, 1.2, .7)]:
        inner.append(circle(x, y, r, "#FFFFFF", f' opacity="{op}"'))
    inner.append(f'<path d="{sparkle(300, 306, 7)}" fill="#FFFFFF" opacity=".9"/>')
    inner.append(circle(300, 646, 120, f"url(#{p}sun)"))
    far = "M206 646 V604 H236 V588 Q246 574 256 588 V610 H344 V588 Q354 574 364 588 V604 H394 V646 Z"
    inner.append(f'<path d="{far}" fill="#6B72B8" opacity=".55"/>')
    near = ("M262 646 V606 H338 V646 Z M268 606 C268 584 286 576 300 560 C314 576 332 584 332 606 Z "
            "M298.5 560 V548 H301.5 V560 Z M226 646 V584 H238 V646 Z M230 584 L232 560 L234 584 Z "
            "M362 646 V584 H374 V646 Z M366 584 L368 560 L370 584 Z")
    inner.append(f'<path d="{near}" fill="{BLUE_DEEP}"/>')
    inner.append(f'<path d="{crescent(300, 540, 6, 5, 2.4, -1.8)}" fill="{GOLD_HI}"/>')
    inner.append(f'<path d="M{dx0+36} {dbot} V612 Q{dx0+36} 600 {dx0+46} 600 Q{dx0+56} 600 {dx0+56} 612 V{dbot} Z" fill="#FFE29A" opacity=".0"/>')
    s.append(f'<g clip-path="url(#{p}dclip)">{"".join(inner)}</g>')
    # trim: double gold line, studs, a khatam keystone
    s.append(f'<path d="{arch_path(dx0-12, dx1+12, dtop-20, dspring, dbot)}" fill="none" stroke="url(#{p}gold)" stroke-width="3"/>')
    s.append(f'<path d="{door}" fill="none" stroke="url(#{p}gold)" stroke-width="2"/>')
    for x in (dx0 - 12, dx1 + 12):
        s.append(circle(x, dspring, 4, f"url(#{p}gold)"))
    s.append(circle(300, dtop - 34, 12, CREAM_HI))
    s.append(f'<path d="{star8(300, dtop - 34, 9)}" fill="url(#{p}gold)"/>')
    # lanterns flanking the door
    s.append(lantern(p, 150, 200))
    s.append(lantern(p, 450, 200))
    # steps up to the threshold
    for i, (w, h, col) in enumerate([(236, 13, CREAM_LO), (272, 15, LINE), (312, 18, LINE_DK)]):
        y = dbot + [0, 13, 28][i]
        s.append(rrect(300 - w / 2, y, w, h, 6, col))
        s.append(rrect(300 - w / 2, y, w, 3, 1.5, "#FFFFFF", ' opacity=".5"'))
    return compose(p, defs, "".join(s))


# ═══ Paywall — the good tree ════════════════════════════════════════════════
# Ibrahim 14:24–25: a good word is like a good tree, its root firm and its
# branches in the sky, giving its fruit every season. A date palm in silhouette
# against a rising dawn, dunes fading into the blue, fine gold roots below.
# The sky is left transparent so the app's own backdrop shows through, and
# every layer fades at its edges, so nothing sits on the blue like a sticker.
#
# The scene is composed on 600×560 but written on a 900×560 canvas (GT_PAD of
# land and sky either side), so the app can fit it by height and crop the
# sides: the dunes always run off both edges of the screen, never end in one.
#
# Written as six layers on one canvas, back to front, so the app can
# move each on its own (`GoodTreeScene`): stars twinkle, the dawn rises and
# breathes, the land is still, the roots fade up, the ground and trunk are
# still, and the crown (fronds + dates) sways about the top of the trunk.
GT_W, GT_H = 600, 560
GT_PAD = 150            # extra land and sky either side of the composition
GT_NAVY, GT_NAVY2, GT_NAVY3, GT_DAWN = "#0E1B4D", "#13246A", "#1B3285", "#FFE2A8"
GT_BASE = (292, 452)    # where the trunk meets the ground
GT_CROWN = (316, 214)   # where the fronds spring from — the sway's pivot

GT_FRONDS = [   # angle, length, droop, leaflet width, curl — back to front
    (156, 146, 84, 32, 0.0), (28, 158, 100, 32, 0.0), (118, 112, 44, 28, 0.0),
    (74, 128, 52, 28, 0.0), (184, 128, 120, 26, 0.0), (-2, 134, 136, 26, 0.0),
    (97, 96, 30, 24, 0.0), (138, 150, 70, 34, 0.0), (52, 140, 78, 34, 0.0),
    (212, 104, 128, 22, 0.0), (-28, 110, 134, 22, 0.0), (166, 120, 104, 28, 0.0),
    (14, 124, 112, 28, 0.0),
]


def _gt_line(points):
    return "M" + " L".join(f"{f(x)} {f(y)}" for x, y in points)


def _gt_bez(p0, p1, p2, p3, t):
    u = 1 - t
    return (u**3 * p0[0] + 3*u*u*t * p1[0] + 3*u*t*t * p2[0] + t**3 * p3[0],
            u**3 * p0[1] + 3*u*u*t * p1[1] + 3*u*t*t * p2[1] + t**3 * p3[1])


def _gt_ridge(y0, amp, phase, freq=1.0, n=90):
    pts = []
    for i in range(n + 1):
        x = -20 - GT_PAD + (GT_W + 40 + 2 * GT_PAD) * i / n
        y = y0 - amp * (0.6 * math.sin(freq * x / 95 + phase) + 0.4 * math.sin(freq * x / 41 + phase * 1.7))
        pts.append((x, y))
    return pts


def _gt_trunk():
    p0, p3 = GT_BASE, GT_CROWN
    p1, p2 = (282, 380), (322, 290)
    left, right, rings = [], [], []
    n = 40
    for i in range(n + 1):
        t = i / n
        x, y = _gt_bez(p0, p1, p2, p3, t)
        x2, y2 = _gt_bez(p0, p1, p2, p3, min(1, t + 0.01))
        a = math.atan2(y2 - y, x2 - x) + math.pi / 2
        w = 11.5 - 5 * t + (3 if t < 0.06 else 0) * (1 - t / 0.06)   # flared foot
        left.append((x + w * math.cos(a), y + w * math.sin(a)))
        right.append((x - w * math.cos(a), y - w * math.sin(a)))
        if 0.04 < t < 0.97 and i % 2 == 0:
            c = (x - 2.2 * math.sin(a + math.pi / 2), y + 2.2)   # a leaf-scar chevron
            rings.append(_gt_line([left[-1], c, right[-1]]))
    return poly_path(left + right[::-1]), rings


def _gt_frond(angle_deg, length, droop, width, curl=0.0):
    """A pinnate frond: a curved spine with leaflets combed towards the tip."""
    a = math.radians(angle_deg)
    cx, cy = GT_CROWN
    tip = (cx + length * math.cos(a), cy - length * math.sin(a) + droop)
    c1 = (cx + length * 0.45 * math.cos(a), cy - length * 0.45 * math.sin(a) - length * 0.18)
    c2 = (cx + length * 0.85 * math.cos(a), cy - length * 0.85 * math.sin(a) + droop * 0.35 - length * curl)
    spine = [_gt_bez(GT_CROWN, c1, c2, tip, i / 60) for i in range(61)]
    leaflets = []
    for i in range(3, 60):
        t = i / 60
        x, y = spine[i]
        x2, y2 = spine[i + 1]
        d = math.atan2(y2 - y, x2 - x)
        span = width * min(1, t * 5) * (1 - t) ** 0.75
        for side in (1, -1):
            la = d + side * math.radians(30)
            lx = x + span * math.cos(la)
            ly = y + span * math.sin(la) + span * 0.18
            nx, ny = -math.sin(d) * 2.1, math.cos(d) * 2.1
            leaflets.append(poly_path([(x + nx, y + ny), (lx, ly), (x - nx, y - ny)]))
    return spine, leaflets


def _gt_dates(rng, cx, cy, n=22, spread=13, drop=30):
    out = [f'<path d="{_gt_line([GT_CROWN, ((GT_CROWN[0] + cx) / 2, GT_CROWN[1] + 4), (cx, cy)])}" stroke="{GOLD}" stroke-width="2" fill="none" stroke-linecap="round"/>']
    for i in range(n):
        t = i / (n - 1)
        r = spread * (1 - 0.55 * t) * math.sqrt(rng.random())
        a = rng.random() * 2 * math.pi
        x = cx + r * math.cos(a)
        y = cy + 4 + drop * t + r * 0.35 * math.sin(a)
        out.append(f'<ellipse cx="{f(x)}" cy="{f(y)}" rx="3.4" ry="4.4" fill="url(#gtdate)"/>')
    return "".join(out)


def _gt_roots(rng):
    out = []
    bx, by = GT_BASE[0], GT_BASE[1] + 2
    for k, (ang, ln) in enumerate([(-70, 70), (-100, 82), (-125, 62), (-52, 58), (-142, 44), (-30, 40), (-88, 96)]):
        a = math.radians(ang)
        pts = [(bx, by)]
        x, y = bx, by
        for i in range(12):
            x += (ln / 12) * math.cos(a) + rng.uniform(-1.5, 1.5)
            y -= (ln / 12) * math.sin(a)
            a += rng.uniform(-0.08, 0.08)
            pts.append((x, y))
        out.append(f'<path d="{_gt_line(pts)}" stroke="url(#gtroot)" stroke-width="{1.6 if k % 2 else 1.1}" fill="none" stroke-linecap="round"/>')
        fx, fy = pts[8]
        fa = math.radians(ang + (25 if k % 2 else -25))
        out.append(f'<path d="{_gt_line([(fx, fy), (fx + 22 * math.cos(fa), fy - 22 * math.sin(fa))])}" stroke="url(#gtroot)" stroke-width="0.9" fill="none" stroke-linecap="round"/>')
    return "".join(out)


def _gt_y_at(line_pts, x):
    """The height of a ridge line at x."""
    return min(line_pts, key=lambda p: abs(p[0] - x))[1]


def _gt_small_palm(x, y, s, fill, op):
    """A distant palm on a dune line: trunk and a few fronds, no detail."""
    out = [f'<path d="M{f(x - 1.6*s)} {f(y)} Q{f(x + 2*s)} {f(y - 30*s)} {f(x + 4*s)} {f(y - 56*s)} L{f(x + 6*s)} {f(y - 56*s)} Q{f(x + 4*s)} {f(y - 30*s)} {f(x + 1.6*s)} {f(y)} Z" fill="{fill}" opacity="{op}"/>']
    cx, cy = x + 5 * s, y - 56 * s
    for ang, ln, dr in [(160, 30, 18), (20, 30, 18), (120, 24, 4), (60, 24, 4), (190, 24, 26), (-10, 24, 26), (90, 18, -2)]:
        a = math.radians(ang)
        tx, ty = cx + ln * s * math.cos(a), cy - ln * s * math.sin(a) + dr * s
        mx, my = cx + ln * s * 0.5 * math.cos(a), cy - ln * s * 0.5 * math.sin(a) - 6 * s
        out.append(f'<path d="M{f(cx)} {f(cy)} Q{f(mx)} {f(my)} {f(tx)} {f(ty)} Q{f(mx)} {f(my + 5*s)} {f(cx)} {f(cy + 2*s)} Z" fill="{fill}" opacity="{op}"/>')
    return "".join(out)


def good_tree_layers():
    """{layer name: svg}. Each file carries only the gradients it uses."""
    rng = random.Random(7)
    g = {
        "dawn": rad("gtdawn", 250, 420, 330, [(0, GT_DAWN, .8), (.3, "#F6C98A", .36), (.62, "#C79BD0", .12), (1, "#C79BD0", 0)])
                + rad("gtsun", 250, 418, 54, [(0, "#FFF6DD", 1), (.7, "#FFE6B0", .85), (1, "#FFE6B0", 0)]),
        "land": lin("gtfar", 0, 380, 0, 560, [(0, "#3C55B8", .55), (1, "#3C55B8", 0)])
                + lin("gtmid", 0, 410, 0, 560, [(0, GT_NAVY3, .85), (.75, GT_NAVY3, .25), (1, GT_NAVY3, 0)])
                + rad("gthalo", 316, 230, 170, [(0, "#FFF0C8", .22), (1, "#FFF0C8", 0)]),
        "roots": lin("gtroot", 0, 452, 0, 545, [(0, GOLD_HI, 1), (.6, GOLD_HI, .45), (1, GOLD_HI, 0)]),
        "ground": lin("gtnear", 0, 440, 0, 560, [(0, GT_NAVY, .95), (.45, GT_NAVY, .5), (1, GT_NAVY, 0)])
                  + lin("gtrim", 0, 432, 0, 452, [(0, GOLD_HI, .9), (1, GOLD_HI, 0)])
                  + lin("gttrunk", 270, 0, 330, 0, [(0, GT_NAVY, 1), (.7, GT_NAVY2, 1), (1, "#22388C", 1)]),
        "crown": '<radialGradient id="gtdate" cx="0.38" cy="0.32" r="0.75"><stop offset="0" stop-color="#F0C66A"/><stop offset="1" stop-color="#C4962A"/></radialGradient>',
    }
    s = {}
    stars = []
    for _ in range(26):
        x, y = rng.uniform(20 - GT_PAD, 580 + GT_PAD), rng.uniform(10, 300)
        stars.append(circle(x, y, rng.uniform(.8, 1.7), "#FFFFFF", f' opacity="{f(rng.uniform(.15, .55) * (1 - y / 360))}"'))
    s["stars"] = "".join(stars)
    # As round as its gradient, or the glow ends in a visible edge above the sun.
    s["dawn"] = circle(250, 420, 330, "url(#gtdawn)") + circle(250, 418, 54, "url(#gtsun)")
    far_line = _gt_ridge(398, 10, 0.4)
    mid_line = _gt_ridge(426, 8, 2.1, 1.3)
    edge_r, edge_l = GT_W + 20 + GT_PAD, -20 - GT_PAD
    s["land"] = (f'<path d="{poly_path(far_line + [(edge_r, GT_H), (edge_l, GT_H)])}" fill="url(#gtfar)"/>'
                 + _gt_small_palm(470, _gt_y_at(far_line, 470) + 2, 0.9, "#2A3F9C", .8)
                 + _gt_small_palm(512, _gt_y_at(far_line, 512) + 2, 0.62, "#2A3F9C", .7)
                 + f'<path d="{poly_path(mid_line + [(edge_r, GT_H), (edge_l, GT_H)])}" fill="url(#gtmid)"/>'
                 + _gt_small_palm(110, _gt_y_at(mid_line, 110) + 3, 1.05, GT_NAVY3, .9)
                 + circle(316, 230, 170, "url(#gthalo)"))
    s["roots"] = _gt_roots(rng)
    near = []
    for i in range(91):
        x = -20 - GT_PAD + (GT_W + 40 + 2 * GT_PAD) * i / 90
        near.append((x, 470 - 26 * math.exp(-((x - 292) / 150) ** 2) - 6 * math.sin(x / 70)))
    tr, rings = _gt_trunk()
    s["ground"] = (f'<path d="{poly_path(near + [(GT_W + 20 + GT_PAD, GT_H), (-20 - GT_PAD, GT_H)])}" fill="url(#gtnear)"/>'
                   + f'<path d="{_gt_line([(x, y) for x, y in near if 120 < x < 470])}" stroke="url(#gtrim)" stroke-opacity=".55" stroke-width="1.4" fill="none"/>'
                   + f'<path d="{tr}" fill="url(#gttrunk)"/>'
                   + "".join(f'<path d="{r}" stroke="#2B47A8" stroke-opacity=".55" stroke-width="1.2" fill="none"/>' for r in rings))
    crown = [_gt_dates(rng, 300, 236), _gt_dates(rng, 334, 240, n=18, spread=11, drop=26)]
    for k, (ang, ln, dr, wd, cu) in enumerate(GT_FRONDS):
        spine, leaflets = _gt_frond(ang, ln, dr, wd, cu)
        col = GT_NAVY2 if k < 2 else GT_NAVY
        crown.append(f'<path d="{"".join(leaflets)}" fill="{col}"/>'
                     + f'<path d="{_gt_line(spine)}" stroke="{col}" stroke-width="3" fill="none" stroke-linecap="round"/>'
                     + f'<path d="{_gt_line(spine[2:40])}" stroke="{GOLD_HI}" stroke-opacity=".22" stroke-width="1" fill="none" stroke-linecap="round"/>')
    s["crown"] = "".join(crown)
    # userSpaceOnUse gradients resolve in the referencing element's space, so
    # they move with the translated group and need no shift of their own.
    return {f"good_tree_{k}": svg(f'<g transform="translate({GT_PAD} 0)">{s[k]}</g>',
                                  g.get(k, ""), GT_W + 2 * GT_PAD, GT_H)
            for k in ["stars", "dawn", "land", "roots", "ground", "crown"]}



# ═══ Login hero objects ═════════════════════════════════════════════════════
# Six small objects that float around the logo on the login screen, one per
# thing Nafia actually does. Each is its own transparent SVG (its own gradient
# ids — they are separate files) so the app can move them independently. Drawn
# upright; the app tilts them.

def svg_padded(content, defs, w, h, pad=10):
    """`svg`, on a canvas `pad` px larger on every side. Soft shadows, rims and
    badges reach past the nominal w x h; without room they are cut off flat at the
    canvas edge (test/widgets/onboarding/login_objects_test.dart looks for it)."""
    return svg(f'<g transform="translate({pad} {pad})">{content}</g>', defs, w + 2 * pad, h + 2 * pad)


def _coin(p, cx, cy, r):
    return (
        f'<circle cx="{f(cx)}" cy="{f(cy + r * .12)}" r="{f(r)}" fill="url(#{p}edge)"/>'
        f'<circle cx="{f(cx)}" cy="{f(cy)}" r="{f(r)}" fill="url(#{p}face)"/>'
        f'<circle cx="{f(cx)}" cy="{f(cy)}" r="{f(r * .8)}" fill="none" stroke="url(#{p}rim)" stroke-width="{f(r * .075)}"/>'
        f'<path d="{crescent(cx - r * .07, cy + r * .02, r * .44, r * .36, r * .15, -r * .11)}" fill="#FFF3CF"/>'
        f'<path d="{star8(cx + r * .3, cy - r * .2, r * .14)}" fill="#FFF3CF"/>'
        f'<path d="M{f(cx - r * .64)} {f(cy - r * .42)} A{f(r * .78)} {f(r * .78)} 0 0 1 {f(cx + r * .05)} {f(cy - r * .78)}" '
        f'stroke="#FFFFFF" stroke-opacity=".6" stroke-width="{f(r * .055)}" fill="none" stroke-linecap="round"/>'
    )


def login_coin(p="o"):
    defs = (
        lin(f"{p}face", 0, 20, 0, 130, [(0, "#F8E19A"), (1, "#C4962A")])
        + lin(f"{p}edge", 0, 20, 0, 130, [(0, "#B58A23"), (1, "#8A6516")])
        + lin(f"{p}rim", 20, 20, 130, 130, [(0, "#FFF1C9"), (1, "#D8AC40")])
    )
    body = (
        _coin(p, 104, 40, 20)
        + _coin(p, 62, 84, 44)
        + f'<path d="{sparkle(24, 34, 9)}" fill="#FFFFFF" opacity=".9"/>'
        + f'<path d="M110 66 Q116 80 104 96" stroke="{GOLD_HI}" stroke-width="2" stroke-dasharray="1 6" stroke-linecap="round" fill="none" opacity=".8"/>'
    )
    return svg(body, defs, 140, 140)


def login_card(p="o"):
    w, h = 170, 112
    defs = (
        lin(f"{p}card", 10, 10, 160, 100, [(0, "#4B7BF5"), (.55, "#2C54C9"), (1, BLUE_DEEP)])
        + lin(f"{p}chip", 0, 0, 30, 24, [(0, "#F0CC74"), (1, "#B58A23")])
        + lin(f"{p}sheen", 0, 0, 170, 0, [(0, "#FFFFFF", .22), (1, "#FFFFFF", 0)])
    )
    body = (
        soft_shadow(10, 12, 150, 92, 16, layers=((0, 6, .10),))
        + rrect(10, 8, 150, 92, 16, f"url(#{p}card)")
        + f'<path d="M10 24 A16 16 0 0 1 26 8 H110 Q60 40 10 70 Z" fill="url(#{p}sheen)"/>'
        + rrect(26, 26, 30, 23, 5, f"url(#{p}chip)")
        + f'<path d="M26 37.5 H56 M41 26 V49" stroke="#000" stroke-opacity=".16" stroke-width="1"/>'
        + f'<path d="M126 28 Q134 36 126 44 M133 24 Q145 36 133 48 M140 20 Q156 36 140 52" stroke="#FFFFFF" stroke-opacity=".7" stroke-width="2.2" fill="none" stroke-linecap="round"/>'
        + "".join(rrect(26 + i * 28, 70, 20, 6, 3, "#FFFFFF", ' opacity=".6"') for i in range(4))
        + f'<path d="{crescent(139, 81, 9, 7.6, 3, -2.2)}" fill="{GOLD_HI}"/>'
        + f'<path d="{sparkle(158, 10, 6)}" fill="#FFFFFF" opacity=".85"/>'
    )
    return svg_padded(body, defs, w, h)


def login_goal(p="o"):
    w = h = 150
    cx, cy, R = 75, 66, 40
    circ = 2 * math.pi * R
    defs = (
        lin(f"{p}ring", 30, 30, 120, 120, [(0, "#4B7BF5"), (1, BLUE_DEEP)])
        + rad(f"{p}disc", 75, 66, 40, [(0, "#FFFFFF"), (1, "#FBF6EC")])
    )
    ang = math.radians(-90 + 360 * .68)
    ex, ey = cx + R * math.cos(ang), cy + R * math.sin(ang)
    body = (
        soft_shadow(10, 8, 130, 130, 28, layers=((0, 6, .10),))
        + rrect(10, 4, 130, 130, 28, "#FFFFFF")
        + circle(cx, cy, R, "none", f' stroke="{MUTED}" stroke-width="10"')
        + circle(cx, cy, R, "none",
                 f' stroke="url(#{p}ring)" stroke-width="10" stroke-linecap="round" '
                 f'stroke-dasharray="{f(circ * .68)} {f(circ)}" transform="rotate(-90 {cx} {cy})"')
        + circle(ex, ey, 7.5, "#FFFFFF") + circle(ex, ey, 5, GOLD)
        + kaaba(cx, cy + 3, 34)
        + rrect(34, 116, 52, 7, 3.5, INK, ' opacity=".75"')
        + rrect(94, 116, 22, 7, 3.5, GOLD)
    )
    return svg(body, defs, w, h)


def login_scale(p="o"):
    w, h = 170, 150
    defs = (
        lin(f"{p}brass", 0, 0, 170, 0, [(0, "#B58A23"), (.5, "#F0CC74"), (1, "#B58A23")])
        + lin(f"{p}coin", 0, 90, 0, 120, [(0, "#F2D07E"), (1, "#B58A23")])
        + lin(f"{p}post", 80, 0, 90, 0, [(0, "#B58A23"), (.5, "#F0CC74"), (1, "#B58A23")])
    )
    by = 30
    body = []
    body.append(f'<path d="M62 140 H108 L102 128 H68 Z" fill="url(#{p}brass)"/>')
    body.append(rrect(80, 34, 10, 96, 5, f"url(#{p}post)"))
    body.append(rrect(24, by - 4, 122, 8, 4, f"url(#{p}brass)"))
    body.append(circle(85, by, 10, f"url(#{p}brass)"))
    body.append(f'<path d="{star8(85, by, 6)}" fill="#FFF1C9"/>')
    for x in (24, 146):
        body.append(circle(x, by, 5, f"url(#{p}brass)"))
        body.append(f'<path d="M{x} {by + 4} L{x - 26} 88 M{x} {by + 4} L{x + 26} 88" stroke="{GOLD}" stroke-width="1.4"/>')
        body.append(f'<path d="M{x - 32} 88 H{x + 32} Q{x + 25} 106 {x} 106 Q{x - 25} 106 {x - 32} 88 Z" fill="url(#{p}brass)"/>')
        body.append(f'<ellipse cx="{x}" cy="88" rx="32" ry="4" fill="#F6E2A6"/>')
    body.append(coin_stack(14, 86, 3, p, rx=10))
    body.append(coin_stack(34, 86, 5, p, rx=10))
    body.append(gold_bar(122, 74, 36, p))
    body.append(gold_bar(130, 62, 32, p))
    body.append(f'<path d="{sparkle(158, 22, 6)}" fill="{GOLD_HI}"/>')
    return svg_padded("".join(body), defs, w, h)


def login_wheat(p="o"):
    # The ears and their awns reach well above and to the sides of the stem's
    # root (about x -29..148, y -53..172 in the coordinates below), so the whole
    # sprig is shifted into a canvas that holds it, with a few px to spare.
    # (At 120x180 the tips were cut off.)
    w, h = 188, 234
    ox, oy = 34, 58
    defs = (
        lin(f"{p}grain", 0, 20, 0, 120, [(0, "#F0CC74"), (1, "#C4962A")])
        + lin(f"{p}stem", 0, 60, 0, 170, [(0, "#D9B45A"), (1, "#8E9F52")])
        + lin(f"{p}leaf", 0, 100, 0, 170, [(0, "#9CC39B"), (1, SAGE_DK)])
    )
    body = []
    seed = (60, 168)
    for ang, L in [(-24, 112), (0, 132), (24, 112)]:
        a = math.radians(ang)
        tx, ty = seed[0] + math.sin(a) * L, seed[1] - math.cos(a) * L
        ca = math.radians(ang * .4)
        cx_, cy_ = seed[0] + math.sin(ca) * L * .55, seed[1] - math.cos(ca) * L * .55
        body.append(f'<path d="M{seed[0]} {seed[1]} Q{f(cx_)} {f(cy_)} {f(tx)} {f(ty)}" stroke="url(#{p}stem)" stroke-width="3" stroke-linecap="round" fill="none"/>')
        body.append(ear(tx, ty, ang * 1.2, 60, p))
    for side in (-1, 1):
        a = math.radians(38 * side)
        ex, ey = seed[0] + math.sin(a) * 70, seed[1] - math.cos(a) * 70
        mx, my = (seed[0] + ex) / 2, (seed[1] + ey) / 2
        nx, ny = math.cos(a) * 11 * side, math.sin(a) * 11 * side
        body.append(f'<path d="M{seed[0]} {seed[1]} Q{f(mx - nx)} {f(my - ny)} {f(ex)} {f(ey)} Q{f(mx + nx * .5)} {f(my + ny * .5)} {seed[0]} {seed[1]} Z" fill="url(#{p}leaf)"/>')
    body.append(rrect(50, 160, 20, 7, 3.5, GOLD))
    return svg(f'<g transform="translate({ox} {oy})">{"".join(body)}</g>', defs, w, h)


def login_receipt(p="o"):
    w, h = 150, 170
    # A torn bottom edge: alternating teeth across the width.
    teeth = "".join(f" L{140 - i * 13 - 6.5} 152 L{140 - i * 13 - 13} 142" for i in range(10))
    paper = f"M10 8 H140 V142{teeth} L10 142 Z"
    defs = lin(f"{p}ok", 0, 0, 30, 30, [(0, "#2BB389"), (1, GREEN)])
    rows = [("bag", GREEN, GREEN_50, 70, 36), ("home", BLUE, BLUE_50, 56, 44), ("heart", GOLD, GOLD_LIGHT, 66, 34)]
    body = [soft_shadow(10, 8, 130, 140, 6, layers=((0, 6, .10),))]
    body.append(f'<path d="{paper}" fill="#FFFFFF"/>')
    body.append(rrect(26, 24, 60, 8, 4, INK, ' opacity=".8"'))
    body.append(rrect(26, 38, 34, 6, 3, INK3, ' opacity=".6"'))
    for i, (g, col, bg, tw, aw) in enumerate(rows):
        ry = 58 + i * 26
        body.append(circle(38, ry + 9, 11, bg))
        body.append(f'<g transform="translate(38 {ry + 9}) scale(.5) translate(-38 -{ry + 9})">{glyph(g, 38, ry + 9, col)}</g>')
        body.append(rrect(56, ry + 4, tw - 20, 6, 3, INK, ' opacity=".7"'))
        body.append(rrect(124 - aw, ry + 4, aw * .5 + 8, 6, 3, GOLD if g == "heart" else INK, ' opacity=".75"'))
    body.append(f'<line x1="22" y1="132" x2="128" y2="132" stroke="{MUTED}" stroke-width="1.5" stroke-dasharray="3 4"/>')
    body.append(circle(138, 16, 14, f"url(#{p}ok)"))
    body.append(circle(138, 16, 14, "none", ' stroke="#FFFFFF" stroke-width="2.6"'))
    body.append(f'<path d="M131.5 16 L136.5 21 L145 11" stroke="#FFFFFF" stroke-width="3" fill="none" stroke-linecap="round" stroke-linejoin="round"/>')
    return svg_padded("".join(body), defs, w, h)

# ═══ Screen background lattice (white, used at low opacity) ════════════════
def lattice(p="l", w=430, h=400, s=54):
    out = []
    for j in range(-1, int(h / s * 2) + 2):
        for i in range(-1, int(w / s) + 2):
            x = i * s + (s / 2 if j % 2 else 0)
            y = j * s / 2
            out.append(star8i(x, y, 15))
            out.append(star8i(x + s/2, y, 6, 22.5))
    return svg(f'<path d="{"".join(out)}" stroke="#FFFFFF" stroke-width="1"/>', "", w, h)


ALL = {
    "welcome": welcome(), "clarity": clarity(), "intention": intention(),
    "giving": giving(), "zakat": zakat(), "connect": connect(), "join": join(),
    **good_tree_layers(), **connect_layers(),
}
# The app paints its lattice with IslamicLatticePainter; this SVG is only for Figma.
if "--lattice" in sys.argv:
    ALL["lattice"] = lattice()
for name, data in ALL.items():
    with open(os.path.join(OUT, f"{name}.svg"), "w") as fh:
        fh.write(data)
    print(name, len(data))

# The login hero's floating objects go to a sibling folder: --login-out DIR
if "--login-out" in sys.argv:
    LOGIN_OUT = sys.argv[sys.argv.index("--login-out") + 1]
    os.makedirs(LOGIN_OUT, exist_ok=True)
    for name, data in {
        "coin": login_coin(), "card": login_card(), "goal": login_goal(),
        "scale": login_scale(), "wheat": login_wheat(), "receipt": login_receipt(),
    }.items():
        with open(os.path.join(LOGIN_OUT, f"{name}.svg"), "w") as fh:
            fh.write(data)
        print("login/" + name, len(data))
