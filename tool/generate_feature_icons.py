"""Generates the Home screen's feature icons as flutter_svg-safe SVG.

    python3 tool/generate_feature_icons.py assets/icons/features
    python3 tool/generate_feature_icons.py assets/icons/features --preview PATH.html

One duotone family on a 24-unit grid, drawn for the Islamic Finance Tools row
and the quick-action / overview tiles. Every glyph is the same recipe — a
rounded 1.6 stroke, a soft tint of the accent behind it, and one solid detail —
and every one carries the same two motifs as the onboarding art
(`generate_onboarding_illustrations.py`): the pointed mihrab arch and the
8-point khatam star (or its crescent cousin).

    bills     arch-topped receipt, khatam seal in the arch
    budgets   khatam dial with a 3/8 slice allocated
    goals     swallowtail pennant bearing a crescent
    reports   arcade of three pointed-arch bars
    amana     a tied, khatam-sealed pouch — wealth held in trust
    sadaqah   a coin with an ear of wheat growing from it (2:261)
    zakat     the mizan, with a khatam fulcrum — what is owed, weighed

All colour is `currentColor` (+ fill-opacity for the tint) so the app themes it
per tile and per light/dark mode. Figma's createNodeFromSvg does not resolve
currentColor, so the Figma import substitutes the hex first.

Constraints honoured (same as the other generators): no filters, masks, text or
CSS — only paths and basic shapes — so one file renders identically in Figma
(createNodeFromSvg) and Flutter (flutter_svg).
"""
import math, os, sys

TINT = 'fill="currentColor" fill-opacity=".2"'
SOLID = 'fill="currentColor" stroke="none"'


def f(v):
    return f"{v:.2f}".rstrip("0").rstrip(".")


def star8(cx, cy, R):
    """Khatam: the 8-point star of two overlapping squares."""
    r = R * math.cos(math.radians(45)) / math.cos(math.radians(22.5))
    p = []
    for i in range(16):
        a = math.radians(i * 22.5 - 90)
        rr = R if i % 2 == 0 else r
        p.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return "M" + " L".join(f"{f(x)} {f(y)}" for x, y in p) + " Z"


def _arc_candidates(p, q, r, centre):
    """Every `A r r 0 large sweep` from p to q that lies on the circle at
    `centre`, with its midpoint. Each arc has two candidate circles through the
    same endpoints, and a short and a long way round each: all four are tried
    and only the ones on the intended circle are kept."""
    (x1, y1), (x2, y2) = p, q
    hx, hy = (x1 - x2) / 2, (y1 - y2) / 2
    d2 = hx * hx + hy * hy
    k0 = math.sqrt(max(r * r / d2 - 1, 0))
    out = []
    for large in (0, 1):
        for sweep in (0, 1):
            k = -k0 if large == sweep else k0
            c = (k * hy + (x1 + x2) / 2, -k * hx + (y1 + y2) / 2)
            if math.hypot(c[0] - centre[0], c[1] - centre[1]) > 1e-6:
                continue
            a1 = math.atan2(y1 - c[1], x1 - c[0])
            a2 = math.atan2(y2 - c[1], x2 - c[0])
            span = ((a2 - a1) if sweep else (a1 - a2)) % (2 * math.pi)
            mid = a1 + (span / 2 if sweep else -span / 2)
            out.append((large, sweep, (c[0] + r * math.cos(mid), c[1] + r * math.sin(mid))))
    return out


def crescent(cx, cy, R, r, dx, dy):
    """Outer disc minus a disc of radius r offset by (dx, dy), as two arcs.

    The arc flags are *solved for*, not guessed: the outer arc is the one on
    the outer circle that stays out of the bite, and the inner arc the one on
    the bite's circle that stays inside the outer disc.
    """
    d = math.hypot(dx, dy)
    a = (R * R - r * r + d * d) / (2 * d)  # distance from outer centre to chord
    h = math.sqrt(max(R * R - a * a, 0))
    ux, uy = dx / d, dy / d
    mx, my = cx + a * ux, cy + a * uy
    p1 = (mx - h * uy, my + h * ux)
    p2 = (mx + h * uy, my - h * ux)
    ix, iy = cx + dx, cy + dy
    ol, osw, _ = next(
        c for c in _arc_candidates(p1, p2, R, (cx, cy))
        if math.hypot(c[2][0] - ix, c[2][1] - iy) > r
    )
    il, isw, _ = next(
        c for c in _arc_candidates(p2, p1, r, (ix, iy))
        if math.hypot(c[2][0] - cx, c[2][1] - cy) < R
    )
    return (
        f"M{f(p1[0])} {f(p1[1])} A{f(R)} {f(R)} 0 {ol} {osw} {f(p2[0])} {f(p2[1])} "
        f"A{f(r)} {f(r)} 0 {il} {isw} {f(p1[0])} {f(p1[1])} Z"
    )


def arch_bar(x0, x1, apex, bottom):
    """A bar whose top is a pointed arch."""
    cx = (x0 + x1) / 2
    s = apex + (x1 - x0) * 0.62
    return (
        f"M{f(x0)} {f(bottom)} V{f(s)} "
        f"C{f(x0)} {f(s - 1.7)} {f(cx - 1.15)} {f(apex + 1.0)} {f(cx)} {f(apex)} "
        f"C{f(cx + 1.15)} {f(apex + 1.0)} {f(x1)} {f(s - 1.7)} {f(x1)} {f(s)} "
        f"V{f(bottom)} Z"
    )


# ── Glyphs ──────────────────────────────────────────────────────────────────
def bills():
    n = 6
    x0, x1, yb, yt = 5, 19, 20.7, 19.1
    teeth = " ".join(
        f"L{f(x1 - (x1 - x0) / n * (i + 1))} {f(yt if i % 2 == 0 else yb)}"
        for i in range(n)
    )
    body = (
        "M5 7.7 C5 5.3 9 4 12 2.1 C15 4 19 5.3 19 7.7 "
        f"V{f(yb)} {teeth} Z"
    )
    return (
        f'<path d="{body}" {TINT}/>'
        f'<path d="M8.6 13.1 H15.4 M8.6 16.1 H12.6"/>'
        f'<path d="{star8(12, 8.5, 2.5)}" {SOLID}/>'
    )


def budgets():
    c, r = 12, 4.8
    ex, ey = c + r * math.cos(math.radians(45)), c + r * math.sin(math.radians(45))
    return (
        f'<path d="{star8(c, c, 10.4)}" {TINT}/>'
        f'<circle cx="{c}" cy="{c}" r="{r}"/>'
        f'<path d="M{c} {c} V{f(c - r)} A{r} {r} 0 0 1 {f(ex)} {f(ey)} Z" {SOLID}/>'
    )


def goals():
    return (
        '<path d="M6.5 3.4 V21 M3.8 21 H9.2"/>'
        '<path d="M6.5 4.6 H19.6 L16.4 8.9 L19.6 13.2 H6.5 Z" ' + TINT + "/>"
        f'<path d="{crescent(11.3, 8.9, 2.5, 2.1, 1.0, -0.35)}" {SOLID}/>'
    )


def reports():
    bars = [(3.1, 7.5, 12.6, False), (9.8, 14.2, 7.6, False), (16.5, 20.9, 2.6, True)]
    out = []
    for x0, x1, apex, solid in bars:
        fill = 'fill="currentColor"' if solid else TINT
        out.append(f'<path d="{arch_bar(x0, x1, apex, 21)}" {fill}/>')
    return "".join(out)


def amana():
    # a pouch of wealth, tied and sealed with the khatam: money held in trust
    return (
        f'<path d="M9.3 3.2 H14.7 L13.5 7.1 H10.5 Z" {TINT}/>'
        f'<path d="M9.6 7.4 C5 9.6 3.4 13 3.4 16 C3.4 19.2 6.8 21 12 21 '
        f'C17.2 21 20.6 19.2 20.6 16 C20.6 13 19 9.6 14.4 7.4 Z" {TINT}/>'
        '<path d="M9.9 7.4 H14.1"/>'
        f'<path d="{star8(12, 14.7, 3.2)}" {SOLID}/>'
    )


def sadaqah():
    # a coin with an ear of wheat growing from it — Al-Baqarah 2:261, the
    # onboarding Giving slide's seed: what is given grows
    def grain(cx, cy, rot):
        return (
            f'<path transform="translate({f(cx)} {f(cy)}) rotate({rot})" '
            f'd="M0 -2.5 C1.7 -1.1 1.7 1.1 0 2.5 C-1.7 1.1 -1.7 -1.1 0 -2.5 Z" {SOLID}/>'
        )

    ear = "".join(
        [
            grain(8.8, 9.0, -44),
            grain(15.2, 9.0, 44),
            grain(9.2, 5.5, -44),
            grain(14.8, 5.5, 44),
            grain(12, 2.8, 0),
        ]
    )
    return (
        f'<circle cx="12" cy="16.8" r="5.2" {TINT}/>'
        '<path d="M12 11.9 V5" stroke-width="1.3"/>'
        + ear
        + f'<path d="{crescent(12, 16.9, 2.4, 2.0, 0.9, -0.3)}" {SOLID}/>'
    )


def zakat():
    def pan(cx):
        return (
            f'<path d="M{f(cx - 3)} 14.2 H{f(cx + 3)} C{f(cx + 3)} 16.6 {f(cx + 1.5)} 17.6 {f(cx)} 17.6 '
            f'C{f(cx - 1.5)} 17.6 {f(cx - 3)} 16.6 {f(cx - 3)} 14.2 Z" {TINT}/>'
            f'<path d="M{f(cx)} 7.6 L{f(cx - 3)} 14.2 M{f(cx)} 7.6 L{f(cx + 3)} 14.2"/>'
        )

    return (
        '<path d="M12 7.4 V21 M8 21 H16 M4.5 7.6 H19.5"/>'
        + pan(4.5)
        + pan(19.5)
        + f'<path d="{star8(12, 5.1, 3.1)}" {SOLID}/>'
    )


ICONS = {
    "bills": bills,
    "budgets": budgets,
    "goals": goals,
    "reports": reports,
    "amana": amana,
    "sadaqah": sadaqah,
    "zakat": zakat,
}

# Home-screen accent each icon is drawn for (light mode) — used by the preview
# and by the Figma import; the app itself passes the theme colour at runtime.
ACCENTS = {
    "bills": "#C4962A",
    "budgets": "#1D4ED8",
    "goals": "#7C3AED",
    "reports": "#0D9488",
    "amana": "#7C3AED",
    "sadaqah": "#C4962A",
    "zakat": "#0D9488",
}


def svg(name, color="currentColor"):
    body = ICONS[name]()
    if color != "currentColor":
        body = body.replace("currentColor", color)
    return (
        '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" '
        f'stroke="{color}" stroke-width="1.6" stroke-linecap="round" '
        f'stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">{body}</svg>\n'
    )


def preview(path):
    cells = []
    for n in ICONS:
        c = ACCENTS[n]
        cells.append(
            f'<div class="cell"><div class="big" style="color:{c}">{svg(n)}</div>'
            f'<div class="row">'
            f'<span class="badge" style="color:{c};background:{c}1a;width:52px;height:52px;border-radius:16px">'
            f'<i style="width:26px;height:26px">{svg(n)}</i></span>'
            f'<span class="badge" style="color:{c};background:{c}1a;width:34px;height:34px;border-radius:10px">'
            f'<i style="width:16px;height:16px">{svg(n)}</i></span>'
            f'<span class="badge dark" style="color:{c};background:#1a2540;width:52px;height:52px;border-radius:16px">'
            f'<i style="width:26px;height:26px">{svg(n)}</i></span>'
            f"</div><b>{n}</b></div>"
        )
    html = (
        "<!doctype html><meta charset=utf-8><style>"
        "body{margin:0;padding:24px;background:#F7F3EC;font:13px -apple-system,sans-serif;color:#1C1917}"
        ".grid{display:grid;grid-template-columns:repeat(4,1fr);gap:18px;max-width:900px}"
        ".cell{background:#fff;border-radius:18px;padding:16px;display:flex;flex-direction:column;gap:12px;align-items:flex-start}"
        ".big svg{width:120px;height:120px}.big{background:repeating-linear-gradient(45deg,#fafafa,#fafafa 8px,#fff 8px,#fff 16px);border-radius:8px}"
        ".row{display:flex;gap:10px;align-items:center}"
        ".badge{display:inline-flex;align-items:center;justify-content:center}.badge i svg{width:100%;height:100%}.badge i{display:block}"
        "</style><div class=grid>" + "".join(cells) + "</div>"
    )
    with open(path, "w") as fh:
        fh.write(html)


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if "--preview" in sys.argv:
        pv = sys.argv[sys.argv.index("--preview") + 1]
        args = [a for a in args if a != pv]
        preview(pv)
    if args:
        out = args[0]
        os.makedirs(out, exist_ok=True)
        for n in ICONS:
            with open(os.path.join(out, f"{n}.svg"), "w") as fh:
                fh.write(svg(n))
