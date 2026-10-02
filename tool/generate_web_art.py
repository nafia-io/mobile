"""Generates the nafia.io website art (Figma file "Nafia — Website (nafia.io)",
page "03 Art") as SVG.

    python3 tool/generate_web_art.py OUT_DIR

Reuses the onboarding generator's helpers so the site and the app share one
visual language (mihrab arch, khatam, crescent, gold on brand-blue night).
Same constraints: paths, shapes, gradients and clipPaths only. To change art:
edit here, regenerate, re-upload to Figma (upload_assets) and swap the
matching Art/* component's children — don't hand-edit the Figma copy.
"""
import math, os, random, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
OUTW = sys.argv[1] if len(sys.argv) > 1 else "web_art"
os.makedirs(OUTW, exist_ok=True)
# Pull in the onboarding helpers; its own outputs go to a throwaway dir.
sys.argv = ["x", tempfile.mkdtemp()]
exec(open(os.path.join(HERE, "generate_onboarding_illustrations.py")).read())
rnd = random.Random(7)


def dome_mosque(cx, base, s, windows):
    """A mosque silhouette centred at cx standing on `base`, scale s."""
    d = []
    hw = 70 * s
    d.append(f"M{f(cx-hw)} {f(base)} V{f(base-60*s)} H{f(cx+hw)} V{f(base)} Z")
    d.append(f"M{f(cx-46*s)} {f(base-60*s)} V{f(base-84*s)} H{f(cx+46*s)} V{f(base-60*s)} Z")
    d.append(f"M{f(cx-52*s)} {f(base-82*s)} C{f(cx-52*s)} {f(base-118*s)} {f(cx-24*s)} {f(base-134*s)} {f(cx)} {f(base-158*s)} "
             f"C{f(cx+24*s)} {f(base-134*s)} {f(cx+52*s)} {f(base-118*s)} {f(cx+52*s)} {f(base-82*s)} Z")
    d.append(f"M{f(cx-1.6*s)} {f(base-158*s)} V{f(base-176*s)} H{f(cx+1.6*s)} V{f(base-158*s)} Z")
    for mx in (cx - hw - 14 * s, cx + hw + 14 * s):
        d.append(f"M{f(mx-7*s)} {f(base)} V{f(base-150*s)} H{f(mx+7*s)} V{f(base)} Z")
        d.append(f"M{f(mx-11*s)} {f(base-146*s)} H{f(mx+11*s)} V{f(base-140*s)} H{f(mx-11*s)} Z")
        d.append(f"M{f(mx-6*s)} {f(base-150*s)} L{f(mx)} {f(base-182*s)} L{f(mx+6*s)} {f(base-150*s)} Z")
    if windows is not None:
        for wx in (-36, -12, 12, 36):
            x = cx + wx * s - 6 * s
            windows.append(arch_path(x, x + 12 * s, base - 46 * s, base - 38 * s, base - 18 * s, k=.6, adx=.2, ady=.12))
    return " ".join(d)


def small_dome(cx, base, s):
    return (f"M{f(cx-26*s)} {f(base)} V{f(base-40*s)} H{f(cx+26*s)} V{f(base)} Z "
            f"M{f(cx-22*s)} {f(base-38*s)} C{f(cx-22*s)} {f(base-60*s)} {f(cx-8*s)} {f(base-66*s)} {f(cx)} {f(base-78*s)} "
            f"C{f(cx+8*s)} {f(base-66*s)} {f(cx+22*s)} {f(base-60*s)} {f(cx+22*s)} {f(base-38*s)} Z")


def block_row(x0, x1, base, rng, hmin, hmax):
    d, x = [], x0
    while x < x1:
        w = rng.uniform(40, 110)
        h = rng.uniform(hmin, hmax)
        d.append(f"M{f(x)} {f(base)} V{f(base-h)} H{f(x+w)} V{f(base)} Z")
        x += w + rng.uniform(-6, 4)
    return " ".join(d)


def sky(name, W_, H_, stops, moon=(1180, 170), skyline_h=0, lattice_rows=5, sun=None):
    p = name[:2]
    defs = [lin(f"{p}sky", 0, 0, 0, H_, stops),
            rad(f"{p}moonglow", moon[0], moon[1], 180, [(0, "#FFF6DA", .30), (.4, "#FFF6DA", .08), (1, "#FFF6DA", 0)])]
    if sun:
        defs.append(rad(f"{p}sun", sun[0], sun[1], sun[2], [(0, "#FFE7B0", .9), (.5, "#F6C98A", .35), (1, "#F6C98A", 0)]))
    defs.append(lin(f"{p}far", 0, H_ - 260, 0, H_, [(0, "#2C3F9A"), (1, "#24357F")]))
    defs.append(lin(f"{p}near", 0, H_ - 220, 0, H_, [(0, "#14245E"), (1, "#0F1A33")]))
    s = [f'<rect width="{W_}" height="{H_}" fill="url(#{p}sky)"/>']
    if sun:
        s.append(f'<ellipse cx="{sun[0]}" cy="{sun[1]}" rx="{sun[2]*1.6}" ry="{sun[2]}" fill="url(#{p}sun)"/>')
    # khatam lattice, dissolving downward
    sz = 72
    for j in range(lattice_rows * 2):
        row = []
        for i in range(-1, int(W_ / sz) + 2):
            x = i * sz + (sz / 2 if j % 2 else 0)
            y = j * sz / 2
            row.append(star8i(x, y, 20))
            row.append(star8i(x + sz / 2, y, 7, 22.5))
        op = max(0.0, .085 * (1 - j / (lattice_rows * 2)))
        s.append(f'<path d="{"".join(row)}" stroke="#FFFFFF" stroke-width="1" opacity="{op:.3f}"/>')
    # stars, denser high up
    for _ in range(170):
        x = rnd.uniform(0, W_)
        y = rnd.uniform(0, H_ * .62) ** 1.0
        y = (rnd.random() ** 1.6) * H_ * .7
        r = rnd.choice([.7, .9, 1.1, 1.3, 1.6])
        op = rnd.uniform(.25, .9) * (1 - y / (H_ * .9))
        s.append(circle(x, y, r, "#FFFFFF", f' opacity="{op:.2f}"'))
    for _ in range(9):
        x, y = rnd.uniform(60, W_ - 60), rnd.uniform(40, H_ * .45)
        s.append(f'<path d="{sparkle(x, y, rnd.uniform(4, 8))}" fill="#FFFFFF" opacity="{rnd.uniform(.5,.9):.2f}"/>')
    for _ in range(6):
        x, y = rnd.uniform(60, W_ - 60), rnd.uniform(60, H_ * .5)
        s.append(f'<path d="{star8(x, y, rnd.uniform(4, 7))}" fill="{GOLD_HI}" opacity="{rnd.uniform(.4,.75):.2f}"/>')
    # moon
    mx, my = moon
    s.append(circle(mx, my, 180, f"url(#{p}moonglow)"))
    s.append(f'<path d="{crescent(mx, my, 44, 37.5, 17, -12)}" fill="#FFF3D1"/>')
    if skyline_h:
        base = H_
        far_rng = random.Random(3)
        far = [block_row(0, W_, base - 40, far_rng, 30, 70)]
        for cx, sc in [(140, .7), (520, .55), (900, .62), (1300, .7)]:
            far.append(small_dome(cx, base - 40, sc * 1.6))
        s.append(f'<path d="{" ".join(far)}" fill="url(#{p}far)" opacity=".75"/>')
        wins = []
        near = [f"M0 {base} V{base-34} H{W_} V{base} Z"]
        near.append(dome_mosque(300, base - 30, .95, wins))
        near.append(dome_mosque(1120, base - 30, 1.15, wins))
        near.append(dome_mosque(730, base - 30, .62, wins))
        for cx, sc in [(60, 1), (470, .8), (560, .9), (930, .8), (1400, 1)]:
            near.append(small_dome(cx, base - 30, sc))
        near.append(block_row(0, 200, base - 30, random.Random(5), 20, 46))
        near.append(block_row(1300, W_, base - 30, random.Random(6), 20, 46))
        s.append(f'<path d="{" ".join(near)}" fill="url(#{p}near)"/>')
        s.append(f'<path d="{" ".join(wins)}" fill="#F7C873"/>')
        for cx, sc in [(300, .95), (1120, 1.15), (730, .62)]:
            s.append(f'<path d="{crescent(cx, base - 30 - 186*sc, 7*sc+2, 6*sc+1.6, 3*sc, -2.2*sc)}" fill="{GOLD_HI}"/>')
    defs.append(f'<clipPath id="{p}all"><rect width="{W_}" height="{H_}"/></clipPath>')
    return svg(f'<g clip-path="url(#{p}all)">' + "".join(s) + "</g>", "".join(defs), W_, H_)


def portal_arch(name="portal_arch"):
    """Huge gold mihrab portal; transparent interior so a phone can sit in it."""
    W_, H_ = 640, 780
    x0, x1, top, spring, bot = 70, 570, 120, 360, 740
    p = "pa"
    defs = (lin(f"{p}gold", 0, 0, W_, H_, [(0, GOLD_HI), (.5, GOLD), (1, "#A87C1E")])
            + lin(f"{p}goldv", 0, 0, 0, H_, [(0, "#EBC673"), (1, GOLD)])
            + lin(f"{p}in", 0, top, 0, bot, [(0, "#3A63E0", .55), (1, "#1E3A8A", .15)])
            + rad(f"{p}halo", 320, 420, 380, [(0, "#FFFFFF", .14), (.6, "#FFFFFF", .04), (1, "#FFFFFF", 0)]))
    s = [f'<ellipse cx="320" cy="430" rx="340" ry="380" fill="url(#{p}halo)"/>']
    s.append(f'<path d="{arch_path(x0, x1, top, spring, bot)}" fill="url(#{p}in)"/>')
    # inner lattice inside the arch top
    lat = []
    for j in range(6):
        for i in range(10):
            x = x0 + 10 + i * 56 + (28 if j % 2 else 0)
            y = top + 10 + j * 28
            lat.append(star8i(x, y, 15))
    s.append(f'<clipPath id="{p}clip"><path d="{arch_path(x0, x1, top, spring, bot)}"/></clipPath>')
    s.append(f'<g clip-path="url(#{p}clip)"><path d="{"".join(lat)}" stroke="#FFFFFF" stroke-opacity=".10" stroke-width="1"/></g>')
    s.append(f'<path d="{arch_path(x0-16, x1+16, top-26, spring, bot)}" stroke="url(#{p}gold)" stroke-width="3.5"/>')
    s.append(f'<path d="{arch_path(x0-30, x1+30, top-46, spring, bot)}" stroke="{GOLD_HI}" stroke-opacity=".35" stroke-width="1.4"/>')
    s.append(f'<path d="{arch_path(x0, x1, top, spring, bot)}" stroke="url(#{p}gold)" stroke-width="1.8"/>')
    for x in (x0 - 16, x1 + 16):
        s.append(circle(x, spring, 5.5, f"url(#{p}gold)"))
    t = top - 46
    s.append(rrect(318, t - 36, 4, 38, 2, f"url(#{p}goldv)"))
    s.append(circle(320, t - 8, 6.5, f"url(#{p}goldv)"))
    s.append(circle(320, t - 23, 4.5, f"url(#{p}goldv)"))
    s.append(f'<path d="{crescent(320, t - 50, 13, 11.1, 5.4, -3.8)}" fill="url(#{p}goldv)"/>')
    s.append(rrect(x0 - 44, bot, (x1 - x0) + 88, 14, 7, f"url(#{p}gold)"))
    s.append(rrect(x0 - 24, bot + 18, (x1 - x0) + 48, 6, 3, GOLD, ' opacity=".45"'))
    return svg("".join(s), defs, W_, H_)


def lattice(name, W_, H_, color, sz=64, fade=True, base_op=.9):
    rows = int(H_ / (sz / 2)) + 2
    s = []
    for j in range(rows):
        row = []
        for i in range(-1, int(W_ / sz) + 2):
            x = i * sz + (sz / 2 if j % 2 else 0)
            y = j * sz / 2
            row.append(star8i(x, y, 18))
            row.append(star8i(x + sz / 2, y, 6, 22.5))
        op = base_op * (1 - j / rows) if fade else base_op
        s.append(f'<path d="{"".join(row)}" stroke="{color}" stroke-width="1" opacity="{op:.3f}"/>')
    return svg("".join(s), "", W_, H_)


def pin(x, y, s, fill):
    """Teardrop map pin with a small dome glyph, tip at (x, y)."""
    r = 18 * s
    cy = y - 34 * s
    d = (f"M{f(x)} {f(y)} C{f(x-6*s)} {f(y-12*s)} {f(x-r)} {f(cy+10*s)} {f(x-r)} {f(cy)} "
         f"A{f(r)} {f(r)} 0 1 1 {f(x+r)} {f(cy)} C{f(x+r)} {f(cy+10*s)} {f(x+6*s)} {f(y-12*s)} {f(x)} {f(y)} Z")
    g = (f"M{f(x-8*s)} {f(cy+7*s)} V{f(cy+1*s)} C{f(x-8*s)} {f(cy-5*s)} {f(x-3*s)} {f(cy-7*s)} {f(x)} {f(cy-11*s)} "
         f"C{f(x+3*s)} {f(cy-7*s)} {f(x+8*s)} {f(cy-5*s)} {f(x+8*s)} {f(cy+1*s)} V{f(cy+7*s)} Z")
    return (f'<ellipse cx="{f(x)}" cy="{f(y+1)}" rx="{f(9*s)}" ry="{f(3*s)}" fill="#1E3A8A" opacity=".18"/>'
            f'<path d="{d}" fill="{fill}"/><path d="{g}" fill="#FFFFFF"/>')


def masjid_map():
    W_, H_ = 760, 600
    p = "mm"
    defs = (lin(f"{p}gold", 0, 0, 0, 60, [(0, GOLD_HI), (1, GOLD)]) +
            rad(f"{p}pulse", 330, 330, 70, [(0, "#1D4ED8", .25), (1, "#1D4ED8", 0)]))
    s = [rrect(0, 0, W_, H_, 32, CREAM_HI)]
    # blocks
    br = random.Random(11)
    for gx in range(0, W_, 92):
        for gy in range(0, H_, 84):
            s.append(rrect(gx + 14, gy + 14, 92 - 28 + br.uniform(-6, 6), 84 - 28, 8, "#F1EADD"))
    # park + river
    s.append(f'<path d="M480 60 H640 Q680 60 680 100 V210 Q680 240 650 240 H500 Q470 240 470 210 V80 Z" fill="#DDE9D6"/>')
    for (x, y) in [(520, 110), (560, 150), (610, 120), (600, 190), (530, 190)]:
        s.append(circle(x, y, 12, "#BFD6B5"))
    s.append(f'<path d="M-10 470 C120 430 200 520 340 500 C480 480 560 400 770 430 V490 C560 460 500 540 340 560 C200 580 120 500 -10 530 Z" fill="#DCE6FF"/>')
    # roads
    roads = ["M0 168 H760", "M0 336 H760", "M184 0 V600", "M460 0 V600", "M0 60 L760 520"]
    for r in roads:
        s.append(f'<path d="{r}" stroke="#FFFFFF" stroke-width="16" stroke-linecap="round"/>')
        s.append(f'<path d="{r}" stroke="{LINE}" stroke-width="1" stroke-dasharray="6 8" opacity=".9"/>')
    # dotted route from you to nearest masjid
    s.append(f'<path d="M330 330 C380 300 430 260 462 214" stroke="#1D4ED8" stroke-width="3" stroke-dasharray="1 8" stroke-linecap="round"/>')
    # you are here
    s.append(circle(330, 330, 70, f"url(#{p}pulse)"))
    s.append(circle(330, 330, 30, "none", ' stroke="#1D4ED8" stroke-opacity=".25" stroke-width="1.5"'))
    s.append(circle(330, 330, 11, "#FFFFFF"))
    s.append(circle(330, 330, 7.5, "#1D4ED8"))
    # masjid pins
    for (x, y, sc, c) in [(462, 214, 1.25, f"url(#{p}gold)"), (150, 140, 1, "#1E3A8A"), (610, 400, 1, "#1E3A8A"),
                          (240, 470, 1, "#1E3A8A"), (680, 120, .85, "#1E3A8A"), (90, 380, .85, "#1E3A8A")]:
        s.append(pin(x, y, sc, c))
    defs += f'<clipPath id="{p}all"><rect width="{W_}" height="{H_}" rx="32"/></clipPath>'
    return svg(f'<g clip-path="url(#{p}all)">' + "".join(s) + "</g>", defs, W_, H_)


def wheat_fan():
    """2:261 without the arch: one coin-seed, seven ears — for the round-up viz."""
    W_, H_ = 600, 620
    p = "wf"
    defs = (lin(f"{p}grain", 0, 120, 0, 420, [(0, "#F0CC74"), (1, "#C4962A")])
            + lin(f"{p}stem", 0, 260, 0, 620, [(0, "#D9B45A"), (1, "#8E9F52")])
            + lin(f"{p}leaf", 0, 380, 0, 640, [(0, "#9CC39B"), (1, SAGE_DK)])
            + lin(f"{p}coin", 270, 540, 330, 620, [(0, "#F2D07E"), (1, "#B58A23")])
            + rad(f"{p}glow", 300, 300, 260, [(0, "#FFF3CF", .9), (1, "#FFF3CF", 0)]))
    s = [circle(300, 300, 260, f"url(#{p}glow)")]
    seed = (300, 560)
    ears = []
    for i, ang in enumerate([-42, -28, -14, 0, 14, 28, 42]):
        L = [210, 256, 290, 310, 290, 256, 210][i]
        a = math.radians(ang)
        tipx, tipy = seed[0] + math.sin(a) * L, seed[1] - math.cos(a) * L
        ca = math.radians(ang * .35)
        cx_, cy_ = seed[0] + math.sin(ca) * L * .55, seed[1] - math.cos(ca) * L * .55
        s.append(f'<path d="M{seed[0]} {seed[1]} Q{f(cx_)} {f(cy_)} {f(tipx)} {f(tipy)}" stroke="url(#{p}stem)" stroke-width="3.4" stroke-linecap="round"/>')
        ears.append(ear(tipx, tipy, ang * 1.15, 104, p))
    for side in (-1, 1):
        for (l, w_, r) in [(176, 20, 24), (124, 16, 50), (88, 12, 72)]:
            a = math.radians(r * side)
            lx, ly = seed
            ex, ey = lx + math.sin(a) * l, ly - math.cos(a) * l
            mx, my = (lx + ex) / 2, (ly + ey) / 2
            nx, ny = math.cos(a) * w_ * side, math.sin(a) * w_ * side
            s.append(f'<path d="M{lx} {ly} Q{f(mx-nx)} {f(my-ny)} {f(ex)} {f(ey)} Q{f(mx+nx*.5)} {f(my+ny*.5)} {lx} {ly} Z" fill="url(#{p}leaf)" opacity=".92"/>')
    s.append("".join(ears))
    s.append(circle(300, 562, 34, f"url(#{p}coin)"))
    s.append(circle(300, 562, 26, "none", ' stroke="#FFF1C9" stroke-opacity=".7" stroke-width="2"'))
    s.append(f'<path d="{star8(300, 562, 12)}" fill="#FFF1C9" opacity=".85"/>')
    return svg("".join(s), defs, W_, H_)


def amana(p="a"):
    """Amana — wealth held in trust: a tied pouch sealed with a khatam, beside a
    ledger of what is owed and lent (4:58)."""
    gd, ground = cream_ground(p)
    defs = gd + (lin(f"{p}pouch", 0, 360, 0, 620, [(0, "#3A63E0"), (1, "#1E3A8A")])
                 + lin(f"{p}seal", 0, 470, 0, 540, [(0, "#F2D07E"), (1, "#B58A23")])
                 + lin(f"{p}paper", 0, 300, 0, 600, [(0, "#FFFFFF"), (1, "#F4EEE2")])
                 + rad(f"{p}glow", 300, 420, 230, [(0, "#FFF3CF", .85), (1, "#FFF3CF", 0)]))
    s = [ground, circle(300, 420, 230, f"url(#{p}glow)")]
    # ledger card behind
    s.append(soft_shadow(140, 300, 220, 270, 18))
    s.append(f'<g transform="rotate(-8 250 435)">{rrect(140, 300, 220, 270, 18, f"url(#{p}paper)")}'
             + "".join(rrect(166, 340 + i * 44, 120 - (i % 2) * 34, 9, 4.5, LINE) + rrect(300, 340 + i * 44, 34, 9, 4.5, GREEN if i % 2 else GOLD, ' opacity=".7"') for i in range(5))
             + "</g>")
    # pouch
    body = "M248 640 C196 640 186 588 204 548 C222 508 262 492 270 470 H330 C338 492 378 508 396 548 C414 588 404 640 352 640 Z"
    s.append(f'<ellipse cx="300" cy="646" rx="120" ry="12" fill="#1E3A8A" opacity=".12"/>')
    s.append(f'<path d="{body}" fill="url(#{p}pouch)"/>')
    s.append(f'<path d="M266 470 C250 450 244 430 256 420 C270 432 282 440 300 442 C318 440 330 432 344 420 C356 430 350 450 334 470 Z" fill="#2A4DBF"/>')
    s.append(f'<path d="M262 472 Q300 486 338 472" stroke="{GOLD_HI}" stroke-width="5" stroke-linecap="round"/>')
    s.append(f'<path d="M300 478 Q286 500 276 512 M300 478 Q314 500 324 512" stroke="{GOLD_HI}" stroke-width="3" stroke-linecap="round"/>')
    s.append(f'<path d="{star8(300, 560, 30)}" fill="url(#{p}seal)"/>')
    s.append(f'<path d="{star8(300, 560, 19)}" fill="none" stroke="#FFF1C9" stroke-opacity=".8" stroke-width="1.6"/>')
    s.append(f'<path d="{crescent(298, 560, 9, 7.6, 3.6, -2.6)}" fill="#FFF1C9"/>')
    # coins
    s.append(_coin_simple(p, 430, 600, 18) + _coin_simple(p, 458, 572, 12))
    return compose(p, defs, "".join(s))


def _coin_simple(p, cx, cy, r):
    return (circle(cx, cy, r, f"url(#{p}seal)")
            + circle(cx, cy, r * .65, "none", ' stroke="#FFF1C9" stroke-opacity=".7" stroke-width="1.5"'))


OUT_ITEMS = {
    "hero_sky": sky("hero", 1440, 980, [(0, "#070D22"), (.38, "#0E1E5C"), (.72, "#1A3FB8"), (.9, "#4A5FCB"), (1, "#8A7BC6")],
                    moon=(1210, 150), skyline_h=1, lattice_rows=4),
    "dawn_sky": sky("dawn", 1440, 760, [(0, "#0E1C55"), (.35, "#1C3CA6"), (.6, "#4F62C6"), (.8, "#A58BC0"), (.92, "#E7AC82"), (1, "#F6D08F")],
                    moon=(1180, 140), skyline_h=1, lattice_rows=3, sun=(720, 760, 420)),
    "night_band": sky("band", 1440, 720, [(0, "#0A1128"), (.6, "#12276F"), (1, "#1D4ED8")], moon=(200, 130), skyline_h=0, lattice_rows=4),
    "portal_arch": portal_arch(),
    "lattice_light": lattice("lattice_light", 1440, 640, "#FFFFFF", fade=True, base_op=.10),
    "lattice_cream": lattice("lattice_cream", 1440, 480, LINE, fade=True, base_op=.9),
    "masjid_map": masjid_map(),
    "wheat_fan": wheat_fan(),
    "amana": amana(),
}
for n, data in OUT_ITEMS.items():
    with open(os.path.join(OUTW, f"{n}.svg"), "w") as fh:
        fh.write(data)
    print(n, len(data))
