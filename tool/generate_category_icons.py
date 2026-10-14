"""Generates one icon per transaction subcategory as flutter_svg-safe SVG.

    python3 tool/generate_category_icons.py ../assets/categories
    python3 tool/generate_category_icons.py --preview PATH.html

The first form is the one that ships: the files belong to the `assets` repo, whose sync publishes
them to the public bucket (`categories/{id}.svg`) and writes the icon-set version
(`categories/manifest.json`, derived from their bytes, which the API reports as `revisions.icons`)
— so regenerating, merging the result there and letting it sync is all it takes to roll an icon
out to every device.

Every subcategory in `api/src/main/resources/taxonomy/taxonomy.json` gets a
glyph — and through `providers/plaid.json` every Plaid personal-finance code
lands on one of them. Same family as the Home feature icons
(`generate_feature_icons.py`): a 24-unit grid, a rounded 1.6 stroke, a soft
tint of the accent behind it and one solid detail, all in `currentColor` so the
app tints each glyph with its category colour.

The Islamic touch is kept subtle and only where it belongs: pointed arches
stand in for doors, windows, handles and shackles; the khatam star is a seal,
a chip, a bow or a sparkle; the crescent shows up at night (beds) and on the
mosque. The food is dates and a dallah, the pharmacy is Ibn Sina's mortar and
the study book rests on a rehal. Most glyphs are plain — they have to read as
"Fuel" or "Phone" at 22pt first.

Every "Other …" subcategory is its parent's motif with three dots on its face.
Alcohol and Gambling are struck through with a diagonal slash (`haram`): named
plainly, but marked as haram.

No filters, masks, text or CSS — only paths, basic shapes, groups and
transforms — so one file renders identically in Figma (createNodeFromSvg) and
Flutter (flutter_svg).
"""
import json, math, os, sys

sys.path.insert(0, os.path.dirname(__file__))
from generate_feature_icons import TINT, SOLID, f, star8, crescent, sadaqah  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TAXONOMY = os.path.join(ROOT, "api/src/main/resources/taxonomy/taxonomy.json")


# ── Primitives ──────────────────────────────────────────────────────────────
def P(d, a=""):
    return f'<path d="{d}" {a}/>'


def C(cx, cy, r, a=""):
    return f'<circle cx="{f(cx)}" cy="{f(cy)}" r="{f(r)}" {a}/>'


def rr(x, y, w, h, r):
    r = min(r, w / 2, h / 2)
    return (
        f"M{f(x + r)} {f(y)} H{f(x + w - r)} A{f(r)} {f(r)} 0 0 1 {f(x + w)} {f(y + r)} "
        f"V{f(y + h - r)} A{f(r)} {f(r)} 0 0 1 {f(x + w - r)} {f(y + h)} "
        f"H{f(x + r)} A{f(r)} {f(r)} 0 0 1 {f(x)} {f(y + h - r)} "
        f"V{f(y + r)} A{f(r)} {f(r)} 0 0 1 {f(x + r)} {f(y)} Z"
    )


def arch(x0, x1, spring, bottom, apex, closed=True):
    """A pointed (ogival) arch: straight jambs up to `spring`, two curves
    meeting in a point at `apex`."""
    cx, w, h = (x0 + x1) / 2, x1 - x0, spring - apex
    d = (
        f"M{f(x0)} {f(bottom)} V{f(spring)} "
        f"C{f(x0)} {f(spring - h * .55)} {f(cx - w * .14)} {f(apex + h * .28)} {f(cx)} {f(apex)} "
        f"C{f(cx + w * .14)} {f(apex + h * .28)} {f(x1)} {f(spring - h * .55)} {f(x1)} {f(spring)} "
        f"V{f(bottom)}"
    )
    return d + (" Z" if closed else "")


def pt(cx, cy, r, deg):
    a = math.radians(deg)
    return cx + r * math.cos(a), cy + r * math.sin(a)


def arc(cx, cy, r, a0, a1):
    """Clockwise arc (screen coordinates) from angle a0 to a1, in degrees."""
    x0, y0 = pt(cx, cy, r, a0)
    x1, y1 = pt(cx, cy, r, a1)
    large = 1 if (a1 - a0) % 360 > 180 else 0
    return f"M{f(x0)} {f(y0)} A{f(r)} {f(r)} 0 {large} 1 {f(x1)} {f(y1)}"


def head(x, y, travel, s=2.6):
    """Open arrowhead at (x, y) for a stroke travelling at `travel` degrees."""
    b = travel + 180
    x1, y1 = pt(x, y, s, b - 42)
    x2, y2 = pt(x, y, s, b + 42)
    return f"M{f(x1)} {f(y1)} L{f(x)} {f(y)} L{f(x2)} {f(y2)}"


def dots(cx, cy, gap=2.7, r=1.05):
    """The three dots every 'Other …' glyph carries on its face."""
    return "".join(C(cx + i * gap, cy, r, SOLID) for i in (-1, 0, 1))


def scaled(body, tx, ty, s):
    """Draw `body` (authored on the 24 grid) smaller, keeping a 1.6 stroke."""
    return f'<g transform="translate({f(tx)} {f(ty)}) scale({f(s)})" stroke-width="{f(1.6 / s)}">{body}</g>'


def oval(cx, cy, rx, ry, rot, a=SOLID):
    return (
        f'<ellipse cx="0" cy="0" rx="{f(rx)}" ry="{f(ry)}" '
        f'transform="translate({f(cx)} {f(cy)}) rotate({f(rot)})" {a}/>'
    )


def receipt_body(x0=5, x1=19, top=3, yb=20.7, yt=19.1, n=6):
    teeth = " ".join(
        f"L{f(x1 - (x1 - x0) / n * (i + 1))} {f(yt if i % 2 == 0 else yb)}" for i in range(n)
    )
    return f"M{f(x0)} {f(top + 2)} A2 2 0 0 1 {f(x0 + 2)} {f(top)} H{f(x1 - 2)} A2 2 0 0 1 {f(x1)} {f(top + 2)} V{f(yb)} {teeth} Z"


def heart(cx, top, w, h):
    """A heart `w` wide and `h` tall, its top lobes at `top`."""
    l, r, b = cx - w / 2, cx + w / 2, top + h
    return (
        f"M{f(cx)} {f(b)} C{f(l + w * .1)} {f(top + h * .66)} {f(l)} {f(top + h * .42)} {f(l)} {f(top + h * .26)} "
        f"C{f(l)} {f(top + h * .08)} {f(l + w * .16)} {f(top)} {f(l + w * .3)} {f(top)} "
        f"C{f(cx - w * .08)} {f(top)} {f(cx)} {f(top + h * .12)} {f(cx)} {f(top + h * .22)} "
        f"C{f(cx)} {f(top + h * .12)} {f(cx + w * .08)} {f(top)} {f(r - w * .3)} {f(top)} "
        f"C{f(r - w * .16)} {f(top)} {f(r)} {f(top + h * .08)} {f(r)} {f(top + h * .26)} "
        f"C{f(r)} {f(top + h * .42)} {f(r - w * .1)} {f(top + h * .66)} {f(cx)} {f(b)} Z"
    )


# Shared motifs ---------------------------------------------------------------
def car_front(sign=False):
    out = (
        P("M6.3 11.2 L7.7 7.3 C8 6.5 8.7 6 9.6 6 H14.4 C15.3 6 16 6.5 16.3 7.3 L17.7 11.2")
        + P(rr(3.6, 11.2, 16.8, 6.6, 2.2), TINT)
        + P("M6.6 17.8 V20 M17.4 17.8 V20")
        + C(7.4, 14.5, 1.15, SOLID) + C(16.6, 14.5, 1.15, SOLID)
        + P("M10.6 15 H13.4")
    )
    if sign:
        out += P(rr(9.6, 2.4, 4.8, 2.4, .9), SOLID)
    return out


def car_side():
    return (
        P("M2.8 16.6 V13.4 C2.8 12.6 3.4 12 4.2 11.8 L6.8 11.2 L9 7.9 C9.4 7.3 10 7 10.7 7 "
          "H15 C15.7 7 16.3 7.3 16.7 7.9 L19 11.1 L20.2 11.5 C20.8 11.7 21.2 12.3 21.2 12.9 V16.6 Z", TINT)
        + P("M6.8 11.2 H19")
        + C(7.2, 16.8, 2.1, SOLID) + C(16.8, 16.8, 2.1, SOLID)
    )


def plane():
    return (
        "M12 2.6 C13 2.6 13.5 3.6 13.5 4.8 V9.4 L21 13.6 V15.8 L13.5 13.6 V18.2 L15.8 19.8 V21.2 "
        "L12 20.2 L8.2 21.2 V19.8 L10.5 18.2 V13.6 L3 15.8 V13.6 L10.5 9.4 V4.8 C10.5 3.6 11 2.6 12 2.6 Z"
    )


def wrench(tx, ty, rot, s=1.0):
    d = (
        "M-2.6 -1 C-2.6 -3 -1.6 -4 -.8 -4.4 V-2 H.8 V-4.4 C1.6 -4 2.6 -3 2.6 -1 "
        "C2.6 .6 1.6 1.4 1 1.6 V8.4 C1 9 .6 9.4 0 9.4 C-.6 9.4 -1 9 -1 8.4 V1.6 C-1.6 1.4 -2.6 .6 -2.6 -1 Z"
    )
    return f'<path transform="translate({f(tx)} {f(ty)}) rotate({rot}) scale({f(s)})" d="{d}" {SOLID}/>'


def house_body():
    return P("M5.4 9.8 L12 4.6 L18.6 9.8 V20.4 H5.4 Z", TINT) + P("M3 11.2 L12 3.6 L21 11.2")


def bag_shape():
    return (
        P("M4.6 8.2 H19.4 L18.5 19.4 C18.4 20.3 17.7 21 16.8 21 H7.2 C6.3 21 5.6 20.3 5.5 19.4 Z", TINT)
        + P("M9 8.2 V6.9 C9 5.2 10.5 4.1 12 3.1 C13.5 4.1 15 5.2 15 6.9 V8.2")
    )


def coin_loop():
    return C(12, 12, 5.4, TINT) + P(arc(12, 12, 8.6, -60, 210)) + P(head(*pt(12, 12, 8.6, 210), 300))


def swap_circle():
    r = 8.2
    return (
        C(12, 12, r - .2, TINT)
        + P(arc(12, 12, r, 200, 330)) + P(head(*pt(12, 12, r, 330), 60, 2.4))
        + P(arc(12, 12, r, 20, 150)) + P(head(*pt(12, 12, r, 150), 240, 2.4))
    )


def coin_stack():
    """Three coins seen from the side, the top one showing its face."""
    return (
        P("M3.4 11.4 V18.6 C3.4 19.9 5.6 21 8.4 21 C11.2 21 13.4 19.9 13.4 18.6 V11.4", TINT)
        + P("M3.4 14 C3.4 15.3 5.6 16.4 8.4 16.4 C11.2 16.4 13.4 15.3 13.4 14 "
            "M3.4 16.4 C3.4 17.7 5.6 18.8 8.4 18.8 C11.2 18.8 13.4 17.7 13.4 16.4")
        + oval(8.4, 11.4, 5, 2.3, 0, TINT)
    )


def wallet():
    return (
        P(rr(2.8, 8.6, 18.4, 12.4, 2.8), TINT)
        + P(rr(14.4, 12, 6.8, 5.4, 1.8))
        + C(17.4, 14.7, 1.05, SOLID)
    )


def building(pediment="triangle"):
    if pediment == "triangle":
        top = P("M2.8 8.6 L12 3 L21.2 8.6 Z", TINT)
    else:
        top = P(arch(2.8, 21.2, 8.6, 8.6, 2.6), TINT)
    return top + P("M3.6 20.6 H20.4 M2.6 20.6 H21.4 M5.6 11 V18 M9.8 11 V18 M14.2 11 V18 M18.4 11 V18")


# ── Glyphs, by category ─────────────────────────────────────────────────────
# income
def benefits():
    return (
        P(arch(7, 17, 8.4, 14, 2.8), TINT)
        + C(12, 8.6, 2.1, SOLID)
        + P("M3 11.2 L6.8 8.9 M21 11.2 L17.2 8.9")
        + P("M3 11.2 V18.6 C3 19.7 3.9 20.6 5 20.6 H19 C20.1 20.6 21 19.7 21 18.6 V11.2 L12 16.6 Z", TINT)
    )


def deposits():
    return (
        P("M3 14 H8 L9.5 16.6 H14.5 L16 14 H21 V18.6 C21 19.7 20.1 20.6 19 20.6 H5 C3.9 20.6 3 19.7 3 18.6 Z", TINT)
        + C(12, 4.4, 2.2, SOLID)
        + P("M12 7.8 V12.6" + head(12, 12.6, 90, 2.5))
    )


def dividends():
    fronds = (
        "M12 9.4 C9.8 6.8 6.6 6.4 3.8 8.2 M12 9.4 C10.8 6 8.6 4.2 6 3.8 "
        "M12 9.4 C14.2 6.8 17.4 6.4 20.2 8.2 M12 9.4 C13.2 6 15.4 4.2 18 3.8"
    )
    return (
        P("M5.4 21 C7.4 18.6 16.6 18.6 18.6 21 Z", TINT)
        + P("M12 20 C12.4 16.6 12.4 13 12 9.6")
        + P(fronds)
        + C(10.3, 11.8, 1.3, SOLID) + C(13.7, 11.8, 1.3, SOLID) + C(12, 13.6, 1.3, SOLID)
    )


def investment_in():
    return (
        coin_stack()
        + P("M18.4 20.4 V7.2")
        + P("M18.4 3 L21.6 7.4 H15.2 Z", SOLID)
    )


def transfer_in():
    return wallet() + P("M8.4 2.6 V9.8" + head(8.4, 9.8, 90, 2.6))


def income_other():
    return C(12, 12, 8.6, TINT) + C(12, 12, 5.8) + dots(12, 12, 2.5, .95)


def pension():
    glass = "M7.5 3 C7.5 8 11 9.6 11 12 C11 14.4 7.5 16 7.5 21 H16.5 C16.5 16 13 14.4 13 12 C13 9.6 16.5 8 16.5 3 Z"
    return (
        P(glass, TINT)
        + P("M5.6 3 H18.4 M5.6 21 H18.4")
        + P("M8.7 20.2 C9.1 17.8 11 16.8 12 15.8 C13 16.8 14.9 17.8 15.3 20.2 Z", SOLID)
        + P("M9.8 7 H14.2 C13.6 8.5 12.6 9.3 12 10 C11.4 9.3 10.4 8.5 9.8 7 Z", SOLID)
    )


def wages():
    return (
        P(rr(3, 8.2, 18, 12.4, 2.4), TINT)
        + P("M9 8.2 V6.9 C9 5.2 10.5 4.1 12 3.1 C13.5 4.1 15 5.2 15 6.9 V8.2")
        + P("M3 13.2 H10.3 M13.7 13.2 H21")
        + P(rr(10.3, 11.5, 3.4, 3.4, .8), SOLID)
    )


def tax_refund():
    return (
        P(receipt_body(), TINT)
        + P("M8.6 7.2 H15.4")
        + P("M10.6 11.4 H13.4 A2.5 2.5 0 0 1 13.4 16.4 H9.8")
        + P("M8.2 11.4 L11.2 9.2 V13.6 Z", SOLID)
    )


# transfers
def withdrawals():
    return (
        P(rr(2.8, 3, 18.4, 6.6, 2.2), TINT)
        + P("M6.8 6.3 H17.2")
        + P(rr(7, 9.6, 10, 11.4, 1.6), TINT)
        + P(star8(12, 15.3, 2.6), SOLID)
    )


def investment_out():
    return (
        coin_stack()
        + P("M18.4 3.6 V16.6")
        + P("M18.4 21 L21.6 16.6 H15.2 Z", SOLID)
    )


def transfer_out():
    return wallet() + P("M8.4 9.8 V2.6" + head(8.4, 2.6, 270, 2.6))


def transfer_other():
    return swap_circle() + dots(12, 12, 2.5, .95)


# loans
def bnpl():
    return (
        bag_shape()
        + C(12, 14.4, 3.7)
        + P("M12 14.4 V10.7 A3.7 3.7 0 0 1 15.7 14.4 Z", SOLID)
    )


def cash_advances():
    return (
        P(rr(2.6, 8.6, 14.4, 10.8, 2.2), TINT)
        + P("M2.6 12 H17")
        + P("M18.8 2.4 L14.8 9 H17.8 L16 14.6 L21.4 7 H18.4 L20.4 2.4 Z", SOLID)
    )


def credit_card_payment():
    return (
        P(rr(2.6, 5, 18.8, 14, 2.4), TINT)
        + P("M2.6 9 H21.4")
        + P(star8(7.2, 14, 2.1), SOLID)
        + P("M13.4 14.1 L15.4 16 L19 12.4")
    )


def mortgage_and_auto():
    return (
        P(arch(6.8, 17.2, 8.2, 12, 2.4), TINT)
        + P(star8(12, 8.2, 2.1), SOLID)
        + P("M12 12 V21 M12 16.8 H15.2 M12 19.6 H14.4")
    )


def loan_other():
    return coin_loop() + dots(12, 12, 2.2, .9)


def personal_loan():
    return (
        P(rr(2.4, 13, 3.2, 8, 1), TINT)
        + P("M5.6 14.4 H8.8 L12.4 15.8 C13.3 16.2 13.3 17.6 12.2 17.6 H9.2")
        + P("M5.6 20.2 H13.4 C14.2 20.2 14.9 20 15.5 19.6 L20.4 16.4 C21.4 15.7 20.8 14.2 19.6 14.6 L14.8 16.4")
        + C(15.2, 7.6, 4.4, TINT)
        + P(star8(15.2, 7.6, 2.2), SOLID)
    )


def student_loan():
    return (
        P("M12 3.6 L21.4 8.2 L12 12.8 L2.6 8.2 Z", TINT)
        + P("M6.4 10.4 V15 C6.4 16.6 9 17.8 12 17.8 C15 17.8 17.6 16.6 17.6 15 V10.4")
        + P("M21.4 8.2 V13.4")
        + C(21.4, 15.4, 1.6, SOLID)
    )


# bank fees
def atm_fees():
    # the machine with a card going in; withdrawals is the note coming out
    return (
        P(rr(3, 3, 14.6, 18, 2.4), TINT)
        + P(rr(5.8, 5.8, 9, 5, 1))
        + C(7.8, 15, .95, SOLID) + C(10.6, 15, .95, SOLID) + C(7.8, 17.9, .95, SOLID) + C(10.6, 17.9, .95, SOLID)
        + P("M13.8 13.4 H21.4 V18.8 H13.8 Z", SOLID)
    )


def foreign_fees():
    return (
        C(10.4, 10.4, 7.8, TINT)
        + P("M10.4 2.6 C7.2 5.6 7.2 15.2 10.4 18.2 M10.4 2.6 C13.6 5.6 13.6 15.2 10.4 18.2 M2.6 10.4 H18.2")
        + C(17.8, 17.8, 3.6, SOLID)
    )


def bank_fees_other():
    return P(receipt_body(), TINT) + P("M8.6 7.2 H15.4") + dots(12, 12.8, 2.7, 1.05)


def overdraft_fees():
    return (
        C(10, 12.6, 7.6, TINT)
        + P("M10 8.4 V12.6 L12.8 14.4")
        + C(10, 12.6, 1, SOLID)
        + P("M20.4 3.6 V9.4")
        + C(20.4, 12.8, 1.05, SOLID)
    )


# interest
def _percent(cx, cy, s=2.8):
    return (
        P(f"M{f(cx - s)} {f(cy + s)} L{f(cx + s)} {f(cy - s)}")
        + C(cx - s * .78, cy - s * .78, 1.35, SOLID)
        + C(cx + s * .78, cy + s * .78, 1.35, SOLID)
    )


def interest_charged():
    return (
        P(rr(2.6, 7, 14.4, 14.4, 4.2), TINT)
        + _percent(9.8, 14.2)
        + P("M15.2 8.8 L21 3" + head(21, 3, -45, 3))
    )


def interest_earned():
    return (
        P(rr(7, 2.6, 14.4, 14.4, 4.2), TINT)
        + _percent(14.2, 9.8)
        + P("M3 21 L8.8 15.2" + head(8.8, 15.2, -45, 3))
    )


# entertainment
def ticket():
    return P("M2.8 6.6 H21.2 V10 A2 2 0 0 0 21.2 14 V17.4 H2.8 V14 A2 2 0 0 0 2.8 10 Z", TINT) + P(
        "M15.6 8 V9.2 M15.6 11.4 V12.6 M15.6 14.8 V16"
    )


def events():
    return ticket() + P(star8(9.2, 12, 3.3), SOLID)


def entertainment_other():
    return (
        P(rr(3, 9.4, 18, 11.4, 2), TINT)
        + P("M3.4 9.2 L19.8 4.6 M7.4 8 L6.2 4.8 M12.4 6.6 L11.2 3.4")
        + dots(12, 15.1, 2.7, 1.05)
    )


def streaming():
    return (
        P(rr(2.8, 7.4, 18.4, 12.6, 2.6), TINT)
        + P("M8.4 3 L12 7.2 L15.6 3")
        + P("M10.2 10.6 L15.4 13.7 L10.2 16.8 Z", SOLID)
    )


def video_games():
    return (
        P("M7.2 7.2 H16.8 C19.4 7.2 21 9.2 21.2 12 L21.6 16 C21.8 18.2 19.8 19.6 18.2 18.2 L16 16.2 H8 "
          "L5.8 18.2 C4.2 19.6 2.2 18.2 2.4 16 L2.8 12 C3 9.2 4.6 7.2 7.2 7.2 Z", TINT)
        + P("M7.6 10.4 V14 M5.8 12.2 H9.4")
        + C(15.6, 13.2, 1.15, SOLID) + C(17.8, 10.9, 1.15, SOLID)
    )


# food & drink
def groceries():
    return (
        C(9.2, 7.8, 2.8)
        + P("M8 5.2 L8.5 4.2 L9.2 5 L9.9 4.2 L10.4 5.2")
        + P("M13.6 10 C13.6 6.6 15.8 4.4 19.6 4 C19.6 7.4 17.4 9.8 13.6 10 Z", SOLID)
        + P("M3 10.6 H21 L19.4 19 C19.2 20 18.4 20.6 17.4 20.6 H6.6 C5.6 20.6 4.8 20 4.6 19 Z", TINT)
        + P("M8.6 13.4 L9.1 17.8 M12 13.4 V17.8 M15.4 13.4 L14.9 17.8")
    )


def snacks():
    return (
        oval(8.2, 8.6, 2.5, 1.5, -24) + oval(12.1, 7, 2.5, 1.5, 8) + oval(15.9, 8.8, 2.5, 1.5, 28)
        + P("M3 12.2 H21 C21 17 17 20.2 12 20.2 C7 20.2 3 17 3 12.2 Z", TINT)
        + P("M9.4 21.4 H14.6")
    )


def coffee():
    body = ("M10.3 9.6 C10.3 12.2 7.2 13.8 7.2 17.4 C7.2 19.4 8.4 20.6 10 20.6 H14 C15.6 20.6 16.8 19.4 "
            "16.8 17.4 C16.8 13.8 13.7 12.2 13.7 9.6 Z")
    return (
        P(body, TINT)
        + P("M9.6 9.6 C9.6 7.4 10.8 6.2 12 4.6 C13.2 6.2 14.4 7.4 14.4 9.6 Z", SOLID)
        + C(12, 3.2, .9, SOLID)
        + P("M8.1 14.6 C5.6 13.8 4.4 11.8 3 8.8")
        + P("M16.4 12.6 C19.4 11.6 20.4 14.6 18.8 16.4 C18.2 17 17.6 17.4 16.9 17.6")
    )


def bars():
    # a plain tumbler with ice — CLAUDE.md keeps alcohol iconography out
    return (
        P("M4.8 3.6 H19.2 L17.6 19.4 C17.5 20.4 16.7 21 15.8 21 H8.2 C7.3 21 6.5 20.4 6.4 19.4 Z", TINT)
        + P("M5.5 10.4 H18.5")
        + f'<rect x="8.6" y="12" width="4" height="4" rx=".8" transform="rotate(-12 10.6 14)" {SOLID}/>'
        + f'<rect x="12.4" y="13.4" width="3.4" height="3.4" rx=".8" transform="rotate(14 14.1 15.1)" {SOLID}/>'
    )


def fast_food():
    return (
        P("M3.6 10.8 C3.6 6.6 7.4 4 12 4 C16.6 4 20.4 6.6 20.4 10.8 Z", TINT)
        + oval(9, 7.4, .9, .5, -20) + oval(12.4, 6.5, .9, .5, 0) + oval(15.2, 8, .9, .5, 20)
        + P(rr(2.8, 13.2, 18.4, 2.4, 1.2), SOLID)
        + P("M3.6 17.6 H20.4 V18.6 C20.4 19.9 19.3 21 18 21 H6 C4.7 21 3.6 19.9 3.6 18.6 Z", TINT)
    )


def food_delivery():
    return (
        P("M8 17 C8 12.6 10.6 9.8 14.2 9.8 C17.8 9.8 20.4 12.6 20.4 17 Z", TINT)
        + C(14.2, 8, 1.35, SOLID)
        + P("M6.4 17 H21.6 M8.2 20.4 H19.8")
        + P("M2.6 11.2 H6 M2.6 14 H5.2 M3.8 8.4 H7.6")
    )


def restaurants():
    return (
        P(star8(12, 12, 6), TINT)
        + C(12, 12, 2.9)
        + P("M2.6 3 V7 C2.6 8.2 3.4 9 4.2 9 M4.2 3 V21 M5.8 3 V7 C5.8 8.2 5 9 4.2 9")
        + P("M20.2 3 C18.2 4.6 17.8 8.4 18.3 12 H20.2 Z", SOLID)
        + P("M20.2 12 V21")
    )


# merchandise
def books_and_stationery():
    return (
        P("M12 6.6 C10 5 6.6 4.4 3 5 V18.4 C6.6 17.8 10 18.4 12 20 Z", TINT)
        + P("M12 6.6 C14 5 17.4 4.4 21 5 V18.4 C17.4 17.8 14 18.4 12 20 Z", TINT)
        + P("M20.8 1.8 L21.8 2.8 L16.4 10.8 L14.6 11.6 L15 9.8 Z", SOLID)
    )


def clothing():
    return (
        P("M8.6 3.6 C9 5.2 10.4 6.2 12 6.2 C13.6 6.2 15 5.2 15.4 3.6 L20.6 6 L19 10.6 L17 9.8 V20.4 H7 "
          "V9.8 L5 10.6 L3.4 6 Z", TINT)
        + P(star8(14.2, 12.2, 1.7), SOLID)
    )


def electronics():
    return (
        P(rr(4.4, 4.4, 15.2, 11, 1.8), TINT)
        + P("M2.6 17.6 H21.4 C21.4 18.9 20.5 19.8 19.2 19.8 H4.8 C3.5 19.8 2.6 18.9 2.6 17.6 Z", SOLID)
    )


def furniture_and_hardware():
    return (
        f'<rect x="-1.5" y="0" width="3" height="14.4" rx="1.5" transform="translate(14.6 9.4) rotate(45)" {TINT}/>'
        + f'<rect x="-5.4" y="-2.3" width="10.8" height="4.6" rx="1.1" transform="translate(15.4 8.6) rotate(45)" {SOLID}/>'
    )


def general_stores():
    scallops = " ".join("a2.35 2.35 0 0 1 -4.7 0" for _ in range(4))
    return (
        P(f"M4.2 3.6 H19.8 L21.4 9 {scallops} Z", TINT)
        + P("M4.4 11.6 V20.6 H19.6 V11.6")
        + P(arch(9.7, 14.3, 16, 20.6, 12.8), SOLID)
    )


def gifts():
    return (
        P(rr(3, 8.6, 18, 4, 1.2), TINT)
        + P("M4.6 12.6 V19.4 C4.6 20.3 5.3 21 6.2 21 H17.8 C18.7 21 19.4 20.3 19.4 19.4 V12.6", TINT)
        + P("M12 8.6 V21")
        + P(star8(12, 5.4, 3.1), SOLID)
    )


def shopping_other():
    return bag_shape() + dots(12, 14.4, 2.7, 1.05)


def pet_supplies():
    bone = (
        C(7.4, 8.1, 1.65, SOLID) + C(7.4, 10.5, 1.65, SOLID)
        + C(16.6, 8.1, 1.65, SOLID) + C(16.6, 10.5, 1.65, SOLID)
        + P(rr(7.4, 8.3, 9.2, 2, 0), SOLID)
    )
    return bone + P("M3.2 14 H20.8 L19.2 19.6 C19 20.3 18.4 20.8 17.6 20.8 H6.4 C5.6 20.8 5 20.3 4.8 19.6 Z", TINT)


def sporting_goods():
    return (
        C(12, 12, 9, TINT)
        + P("M12 3 V21 M3 12 H21 M5.6 5.6 C8.8 8.6 8.8 15.4 5.6 18.4 M18.4 5.6 C15.2 8.6 15.2 15.4 18.4 18.4")
    )


def tobacco_and_vape():
    return (
        P(rr(2.6, 14.2, 18.8, 3.6, .8), TINT)
        + P(rr(2.6, 14.2, 5, 3.6, .8), SOLID)
        + P("M17.6 11.2 C16 9.8 18.4 8.2 16.8 6.4 C15.6 5 16.8 3.8 17.2 3.2 "
            "M20.6 11.2 C19.2 10 21.2 8.6 20 7")
    )


# home
def home_furnishings():
    return (
        P("M5 11.6 V9 C5 6.4 9 5 12 3.6 C15 5 19 6.4 19 9 V11.6")
        + P(rr(2.6, 11.6, 3.6, 7, 1.6), TINT) + P(rr(17.8, 11.6, 3.6, 7, 1.6), TINT)
        + P("M6.2 14.6 H17.8 V18.6 H6.2 Z", TINT)
        + P("M5 18.6 V20.6 M19 18.6 V20.6")
        + P(star8(12, 8.6, 1.9), SOLID)
    )


def home_other():
    return house_body() + dots(12, 15, 2.6, 1)


def home_repair():
    return (
        P(rr(4.4, 10.6, 15.2, 10.6, 2.6), TINT)
        + P("M7.6 10.6 V8.4 C7.6 6 10 4.4 12 3 C14 4.4 16.4 6 16.4 8.4 V10.6")
        + C(12, 14.8, 1.6, SOLID)
        + P("M11.3 15.4 H12.7 L13 18.2 H11 Z", SOLID)
    )


# medical
def dental_and_vision():
    return (
        P("M7.6 3.6 C9.6 3.6 10.4 4.6 12 4.6 C13.6 4.6 14.4 3.6 16.4 3.6 C19.4 3.6 20.6 6.4 20 9.6 "
          "C19.6 12 18.6 13.4 18.2 16 L17.4 19.8 C17.2 20.8 16 21 15.6 20 L13.8 15.2 C13.4 14.2 10.6 14.2 "
          "10.2 15.2 L8.4 20 C8 21 6.8 20.8 6.6 19.8 L5.8 16 C5.4 13.4 4.4 12 4 9.6 C3.4 6.4 4.6 3.6 7.6 3.6 Z", TINT)
        + P(star8(15.2, 8.6, 2), SOLID)
    )


def doctor():
    return (
        P("M6 3 V8.6 C6 12 8 14 10.4 14 C12.8 14 14.8 12 14.8 8.6 V3")
        + C(6, 3, 1, SOLID) + C(14.8, 3, 1, SOLID)
        + P("M10.4 14 V16.4 C10.4 19 12.4 20.6 15 20.6 C17.4 20.6 18.6 19 18.6 16.8 V15.6")
        + C(18.6, 13, 2.6, TINT) + C(18.6, 13, 1, SOLID)
    )


def medical_other():
    return P(heart(12, 4, 18.4, 16.4), TINT) + dots(12, 10.8, 2.7, 1.05)


def pharmacy():
    return (
        P("M6.4 11.4 C5.2 9 5.8 6.6 8.2 5.2 C9 7.6 8.4 10 6.4 11.4 Z")
        + P("M17.2 2.6 C18 2 19.2 2.2 19.6 3 C20 3.8 19.8 4.6 19.2 5 L13.8 11.4 H11.4 Z", SOLID)
        + P("M3.4 11.6 H20.6 C20.6 16.4 17 19.4 12 19.4 C7 19.4 3.4 16.4 3.4 11.6 Z", TINT)
        + P("M8.6 21.2 H15.4")
    )


def _paw(cx, cy, s=1.0):
    pad = (
        f"M{f(cx - 2.6 * s)} {f(cy + 4.6 * s)} C{f(cx - 4.4 * s)} {f(cy + 4.6 * s)} {f(cx - 5 * s)} {f(cy + 2.4 * s)} "
        f"{f(cx - 3.6 * s)} {f(cy + .8 * s)} C{f(cx - 2.4 * s)} {f(cy - .6 * s)} {f(cx - 1.6 * s)} {f(cy - 2 * s)} "
        f"{f(cx)} {f(cy - 2 * s)} C{f(cx + 1.6 * s)} {f(cy - 2 * s)} {f(cx + 2.4 * s)} {f(cy - .6 * s)} "
        f"{f(cx + 3.6 * s)} {f(cy + .8 * s)} C{f(cx + 5 * s)} {f(cy + 2.4 * s)} {f(cx + 4.4 * s)} {f(cy + 4.6 * s)} "
        f"{f(cx + 2.6 * s)} {f(cy + 4.6 * s)} C{f(cx + 1.6 * s)} {f(cy + 4.6 * s)} {f(cx + 1 * s)} {f(cy + 4 * s)} "
        f"{f(cx)} {f(cy + 4 * s)} C{f(cx - 1 * s)} {f(cy + 4 * s)} {f(cx - 1.6 * s)} {f(cy + 4.6 * s)} "
        f"{f(cx - 2.6 * s)} {f(cy + 4.6 * s)} Z"
    )
    toes = (
        oval(cx - 5.4 * s, cy - 2.6 * s, 1.5 * s, 1.9 * s, -20) + oval(cx - 2.4 * s, cy - 5.8 * s, 1.5 * s, 1.9 * s, -8)
        + oval(cx + 2.4 * s, cy - 5.8 * s, 1.5 * s, 1.9 * s, 8) + oval(cx + 5.4 * s, cy - 2.6 * s, 1.5 * s, 1.9 * s, 20)
    )
    return P(pad, TINT) + toes


def veterinary():
    return _paw(10.6, 14.2) + P("M19 2.8 V8.6 M16.1 5.7 H21.9")


def gym():
    return (
        P("M7.6 12 H16.4")
        + P(rr(4.6, 6.6, 3, 10.8, 1.2), TINT) + P(rr(16.4, 6.6, 3, 10.8, 1.2), TINT)
        + P(rr(2.2, 8.8, 2.4, 6.4, 1), SOLID) + P(rr(19.4, 8.8, 2.4, 6.4, 1), SOLID)
    )


def hair_and_beauty():
    return (
        P("M8.6 14.8 L16.6 3 M15.4 14.8 L7.4 3")
        + C(7.2, 17.6, 3, TINT) + C(16.8, 17.6, 3, TINT)
        + C(12, 9.8, 1.15, SOLID)
        + P(star8(19.6, 9.8, 1.9), SOLID)
    )


def laundry():
    return (
        P(rr(3.6, 2.6, 16.8, 18.8, 2.6), TINT)
        + P("M3.6 7 H20.4")
        + C(7, 4.8, .9, SOLID) + C(9.8, 4.8, .9, SOLID)
        + C(12, 14, 4.6)
        + P("M8.05 14.6 C9.4 13.6 10.6 15.6 12 14.6 C13.4 13.6 14.6 15.6 15.95 14.6 A4 4 0 0 1 8.05 14.6 Z", SOLID)
    )


def personal_care_other():
    return (
        P("M9.6 2.8 H14.4 M12 2.8 V6.4 M14.4 2.8 H16.6")
        + P(rr(10, 6.4, 4, 2.4, .6))
        + P(rr(6.4, 8.8, 11.2, 12.4, 3), TINT)
        + dots(12, 15, 2.6, 1)
    )


# pets
def pet_care():
    return (
        P("M6 20.8 C5.2 16.8 6.6 13 10 12.6 C13.4 13 14.8 16.8 14 20.8 Z", TINT)
        + P("M14 20.8 C17.6 20.8 19.6 19.2 19.4 16.6 C19.2 14.6 17.6 14 16.6 14.8")
        + P("M5.6 4 L7.6 6.2 C9.2 5.6 10.8 5.6 12.4 6.2 L14.4 4 L14.6 9 C14.6 11.4 12.6 13 10 13 "
            "C7.4 13 5.4 11.4 5.4 9 Z", TINT)
        + C(8.4, 9.2, .8, SOLID) + C(11.6, 9.2, .8, SOLID)
        + P(heart(18.6, 3.4, 5, 4.6), SOLID)
    )


# insurance
def insurance():
    return (
        P("M12 2.8 C14.8 4.8 17.4 5.6 20 5.6 V11.6 C20 16.2 16.8 19.6 12 21.2 C7.2 19.6 4 16.2 4 11.6 "
          "V5.6 C6.6 5.6 9.2 4.8 12 2.8 Z", TINT)
        + P(star8(12, 11.6, 3.6), SOLID)
    )


# services
def financial_services():
    return (
        P(rr(4.6, 2.6, 14.8, 18.8, 2.6), TINT)
        + P(rr(7.4, 5.4, 9.2, 3.8, 1))
        + "".join(C(x, y, .95, SOLID) for x in (8.6, 12, 15.4) for y in (12.6, 15.4, 18.2))
    )


def car_servicing():
    return scaled(car_front(), 0, 3.4, .86) + wrench(18.4, 4.6, 45, .9)


def childcare():
    return (
        P("M11.6 3.6 A8.4 8.4 0 0 0 3.2 12 H11.6 Z", TINT)
        + P("M3.2 12 H20.4 C20.4 15.4 17.4 17.6 11.8 17.6 C6.2 17.6 3.2 15.4 3.2 12 Z", TINT)
        + P("M20.4 12 V7.6 L22 6.4")
        + C(7.4, 19.8, 1.6, SOLID) + C(16.2, 19.8, 1.6, SOLID)
    )


def home_services():
    return (
        P("M7.2 10 H14 L15 13 V19.4 C15 20.3 14.3 21 13.4 21 H7.8 C6.9 21 6.2 20.3 6.2 19.4 V13 Z", TINT)
        + P("M8 7.4 H13.2 V4.4 H8 Z M13.2 5.4 H15.6 M9.6 7.4 L9 10")
        + P(star8(19, 7.6, 2.5), SOLID)
        + C(18.6, 12.4, .85, SOLID)
    )


def legal_services():
    return (
        P("M12.4 9.6 L3.8 18.2")
        + f'<rect x="-5.4" y="-2.6" width="10.8" height="5.2" rx="1.2" transform="translate(14.8 7.2) rotate(45)" {TINT}/>'
        + P(rr(11.6, 18.4, 9.6, 2.6, 1.2), SOLID)
    )


def _gear(cx=12, cy=12, R=8.8, r=6.8, n=8):
    pts = []
    for i in range(n):
        base = i * 360 / n - 90
        for a, rad in ((-14, r), (-8, R), (8, R), (14, r)):
            pts.append(pt(cx, cy, rad, base + a))
    # close each valley along the inner circle with straight joins
    return "M" + " L".join(f"{f(x)} {f(y)}" for x, y in pts) + " Z"


def services_other():
    return P(_gear(), TINT) + dots(12, 12, 2.5, .95)


def shipping_and_storage():
    return (
        P("M12 2.8 L20.4 7 V16.8 L12 21.2 L3.6 16.8 V7 Z", TINT)
        + P("M3.6 7 L12 11.2 L20.4 7 M12 11.2 V21.2")
        + P("M7.8 4.9 L16.2 9.1 V12.6")
        + P(star8(16.4, 15.4, 1.9), SOLID)
    )


def religious_services():
    return (
        P("M7 14 C7 10.8 9.4 9 12 7.2 C14.6 9 17 10.8 17 14 Z", TINT)
        + P("M12 7.2 V5.8")
        + P(crescent(12, 4, 1.7, 1.4, .7, -.4), SOLID)
        + P("M6 14 H18 V21 H6 Z", TINT)
        + P(arch(10.2, 13.8, 18.2, 21, 15.6), SOLID)
        + P("M3 21 V11.6 M21 21 V11.6")
        + P("M2.1 11.6 L3 8.6 L3.9 11.6 Z M20.1 11.6 L21 8.6 L21.9 11.6 Z", SOLID)
    )


# government
def government_agencies():
    return building() + P(star8(12, 6.4, 1.7), SOLID)


def government_tax():
    return (
        C(12, 5.2, 2.7, TINT)
        + P("M10.6 7.6 L10 12 M13.4 7.6 L14 12")
        + P(rr(4.4, 12, 15.2, 4.4, 1.4), TINT)
        + P(rr(4.4, 18.6, 15.2, 2.2, 1.1), SOLID)
    )


def government_other():
    return (
        P(rr(2.6, 5, 18.8, 14, 2.4), TINT)
        + C(8.2, 10.2, 1.9, SOLID)
        + P("M5.2 15.8 C5.4 14 6.6 13.2 8.2 13.2 C9.8 13.2 11 14 11.2 15.8")
        + dots(16.4, 12, 2.2, .9)
    )


# charity
def nonprofit_donations():
    return (
        P(heart(12, 2.6, 8.8, 7.6), SOLID)
        + P(rr(3.4, 11.4, 17.2, 9.6, 2.2), TINT)
        + P("M9 14.6 H15")
    )


def donations():
    return sadaqah()


# taxes
def tax_payment():
    return P(receipt_body(), TINT) + _percent(12, 11.2, 2.6)


# transportation
def accommodation():
    return (
        P("M3 6 V20.6 M3 15.6 H21 V20.6")
        + P("M3 12 H19 C20.1 12 21 12.9 21 14 V15.6 H3 Z", TINT)
        + P(rr(4.8, 9.4, 4.8, 2.6, 1.2), SOLID)
        + P(crescent(16.6, 6, 2.9, 2.4, 1.15, -.45), SOLID)
    )


def air_travel():
    return f'<path transform="rotate(45 12 12)" d="{plane()}" {TINT}/>'


def bikes_and_scooters():
    return (
        C(6, 16, 3.8, TINT) + C(18, 16, 3.8, TINT)
        + P("M6 16 L9.8 9.4 H15.8 L18 16 M9.8 9.4 L12.6 16 L15.8 9.4 M15.8 9.4 L15 6.6 H17.6 M8 7 H11.2")
        + C(6, 16, 1, SOLID) + C(18, 16, 1, SOLID)
    )


def car_maintenance():
    return (
        P(rr(3.4, 11, 11.6, 9, 1.6), TINT)
        + P("M15 13 L21 8.4 M3.4 13 C1.8 13 1.8 17 3.4 17")
        + P(rr(6.6, 8.4, 4, 2.6, .8))
        + P("M20.6 11.6 C21.4 12.8 21.8 13.4 21.8 14 A1.2 1.2 0 0 1 19.4 14 C19.4 13.4 19.8 12.8 20.6 11.6 Z", SOLID)
    )


def fuel():
    return (
        P(rr(3.6, 3, 10.8, 18, 2), TINT)
        + P(rr(6, 5.6, 6, 4, .8), SOLID)
        + P("M2.6 21 H15.4")
        + P("M14.4 9 H16.4 C17.4 9 18.2 9.8 18.2 10.8 V16.6 C18.2 17.6 19 18.4 19.8 18.4 C20.6 18.4 21.2 17.6 "
            "21.2 16.6 V7.6 L18.8 5.2")
    )


def transport_other():
    return (
        P("M12 21 V11.6 M9.4 21 H14.6")
        + P("M3.6 4 H18.2 L21 7.6 L18.2 11.2 H3.6 Z", TINT)
        + dots(11.6, 7.6, 2.6, 1)
    )


def parking():
    return (
        P(arch(4, 20, 9.4, 20.8, 2.6), TINT)
        + P("M9.6 18 V9.4 H12.8 A2.7 2.7 0 0 1 12.8 14.8 H9.6", 'stroke-width="2"')
    )


def public_transit():
    return (
        P(rr(4.8, 3, 14.4, 15.4, 3), TINT)
        + P(arch(7.4, 16.6, 9, 11.8, 5.4))
        + C(8.6, 15, 1.15, SOLID) + C(15.4, 15, 1.15, SOLID)
        + P("M7.6 18.4 L6.4 21 M16.4 18.4 L17.6 21")
    )


def rideshare():
    return car_front(sign=True)


def tolls():
    return (
        P(rr(2.8, 8.4, 5.6, 12.6, 1.4), TINT)
        + P("M2.2 8.4 H9 M4.4 11 H6.8 M2.2 21 H9")
        + P(rr(8.4, 10, 13, 3, 1.5), TINT)
        + P("M11.6 10 H13.6 L12.6 13 H10.6 Z M16.4 10 H18.4 L17.4 13 H15.4 Z", SOLID)
    )


# travel
def flights():
    return (
        P(rr(2.6, 5, 18.8, 14, 2.4), TINT)
        + P("M15.8 6.4 V8 M15.8 11.2 V12.8 M15.8 16 V17.6")
        + f'<path transform="translate(9.2 12) rotate(45) scale(.42) translate(-12 -12)" d="{plane()}" {SOLID}/>'
        + P("M18.6 9.6 V14.4")
    )


def lodging():
    return (
        P("M4.8 16.4 C4.8 11.6 8 8.6 12 8.6 C16 8.6 19.2 11.6 19.2 16.4 Z", TINT)
        + P("M12 8.6 V6.2 M10.2 5.6 H13.8")
        + P(rr(2.8, 16.4, 18.4, 2.8, 1.4), SOLID)
        + P(crescent(15.2, 12.6, 1.6, 1.3, .6, -.3), SOLID)
    )


def travel_other():
    return (
        P(rr(3, 7.4, 18, 13, 2.6), TINT)
        + P("M9 7.4 V6 C9 4.6 10.6 3.6 12 2.8 C13.4 3.6 15 4.6 15 6 V7.4")
        + dots(12, 13.9, 2.7, 1.05)
    )


def rental_cars():
    key = C(18.4, 5.2, 2.5) + P("M15.9 5.2 H8.8 M11 5.2 V7.4 M13.2 5.2 V6.8")
    return scaled(car_side(), 0, 4.2, .86) + key


# childcare & education
def education():
    return (
        P(star8(12, 4.4, 2.1), SOLID)
        + P("M5 13 L18.6 21 M19 13 L5.4 21")
        + P("M12 10.8 C9.6 9 6.6 8.6 3.4 9.2 V13 C6.6 12.4 9.6 12.8 12 14.6 Z", TINT)
        + P("M12 10.8 C14.4 9 17.4 8.6 20.6 9.2 V13 C17.4 12.4 14.4 12.8 12 14.6 Z", TINT)
    )


# rent
def rent():
    wins = "".join(
        P(arch(x, x + 2.8, y + 1.8, y + 3.8, y), SOLID) for x in (7.4, 13.8) for y in (5.6, 10.6)
    )
    return P(rr(4.6, 3, 14.8, 18, 1.6), TINT) + wins + P(arch(10.4, 13.6, 18.4, 21, 15.8))


# utilities
def energy():
    return (
        P("M12 2.8 C13 6 17.6 8.4 17.6 14 C17.6 18 15 21 12 21 C9 21 6.4 18 6.4 14 C6.4 11 8 9.4 9.2 7.6 "
          "C9.6 9.4 10.6 10.4 11.2 10.8 C11.4 8 11.2 5.6 12 2.8 Z", TINT)
        + P("M12.8 11.2 L9.6 15.8 H12 L11.2 19.2 L14.6 14.4 H12.2 Z", SOLID)
    )


def internet():
    return (
        P(arch(3, 21, 13.2, 13.2, 2.8, closed=False))
        + P(arch(6.6, 17.4, 15, 15, 7.6, closed=False))
        + P(arch(10, 14, 16.8, 16.8, 12.6, closed=False))
        + C(12, 19.8, 1.4, SOLID)
    )


def utilities_other():
    return (
        P("M5.6 8.6 H18.4 V12.6 C18.4 15.8 15.6 18 12 18 C8.4 18 5.6 15.8 5.6 12.6 Z", TINT)
        + P("M9.4 8.6 V3.4 M14.6 8.6 V3.4 M12 18 V21.4")
        + dots(12, 12.6, 2.6, 1)
    )


def phone():
    return (
        P(rr(6, 2.6, 12, 18.8, 2.8), TINT)
        + P(rr(10, 4.4, 4, 1.6, .8), SOLID)
        + P("M10.2 18.4 H13.8")
    )


def water():
    drop = ("M12 2.8 C15.6 7.4 18.4 10.8 18.4 14.4 C18.4 18.2 15.6 21 12 21 C8.4 21 5.6 18.2 5.6 14.4 "
            "C5.6 10.8 8.4 7.4 12 2.8 Z")
    return (
        P(drop, TINT)
        + P("M5.8 15.6 C7.6 14.4 9.4 16.6 12 15.4 C14.6 14.2 16.4 16.4 18.2 15.4 C17.8 18.6 15.2 21 12 21 "
            "C8.8 21 6.2 18.6 5.8 15.6 Z", SOLID)
    )


# other
def haram(body, gap=1.9):
    """Strike a glyph through with a diagonal slash, top-left to bottom-right,
    marking something an Islamic-finance app flags as haram. The glyph is
    clipped away on either side of the slash (two triangles, no mask) so the
    line reads as a cut through it rather than one more stroke on top of it."""
    k = gap * math.sqrt(2)
    return (
        '<clipPath id="haram-cut">'
        f'<path d="M{f(k)} 0 H24 V{f(24 - k)} Z M0 {f(k)} V24 H{f(24 - k)} Z"/>'
        "</clipPath>"
        f'<g clip-path="url(#haram-cut)">{body}</g>'
        + P("M3.4 3.4 L20.6 20.6", 'stroke-width="1.8"')
    )


def alcohol():
    return haram(
        P("M10 2.6 H14 V7 C14 8 16.6 9 16.6 12 V19.6 C16.6 20.5 15.9 21.2 15 21.2 H9 C8.1 21.2 7.4 20.5 7.4 19.6 "
          "V12 C7.4 9 10 8 10 7 Z", TINT)
        + P(rr(7.4, 13, 9.2, 4.4, .6), SOLID)
    )


def gambling():
    # a two: both pips sit off the slash, so none is half cut away
    return haram(P(rr(3.4, 3.4, 17.2, 17.2, 4), TINT) + C(16, 8, 1.4, SOLID) + C(8, 16, 1.4, SOLID))


def uncategorized():
    return (
        P(star8(12, 12, 9.6), TINT)
        + P("M9.8 9.6 C9.8 8.2 10.8 7.4 12 7.4 C13.2 7.4 14.2 8.2 14.2 9.4 C14.2 11 12 11.2 12 13.2")
        + C(12, 16.2, 1.05, SOLID)
    )


# ── Registry ────────────────────────────────────────────────────────────────
def load_taxonomy():
    with open(TAXONOMY) as fh:
        tax = json.load(fh)
    cats = {c["id"]: c for c in tax["categories"]}
    return cats, tax["subcategories"]


def glyph(sub_id):
    fn = globals().get(sub_id)
    if fn is None:
        raise SystemExit(f"no glyph for subcategory '{sub_id}'")
    return fn()


def svg(sub_id, color="currentColor"):
    body = glyph(sub_id)
    if color != "currentColor":
        body = body.replace("currentColor", color)
    return (
        '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" '
        f'stroke="{color}" stroke-width="1.6" stroke-linecap="round" '
        f'stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">{body}</svg>\n'
    )


def preview(path):
    cats, subs = load_taxonomy()
    groups = {}
    for s in subs:
        groups.setdefault(s["category"], []).append(s)
    blocks = []
    for cid, cat in cats.items():
        items = groups.get(cid, [])
        if not items:
            continue
        c = cat["color"]
        cells = "".join(
            f'<div class="cell"><div class="big" style="color:{c}">{svg(s["id"])}</div>'
            f'<div class="row"><span class="badge" style="color:{c};background:{c}1a">{svg(s["id"])}</span>'
            f'<span class="badge dark" style="color:{c}">{svg(s["id"])}</span></div>'
            f'<b>{s["name"]}</b><small>{s["id"]}</small></div>'
            for s in items
        )
        blocks.append(f'<h2 style="color:{c}">{cat["name"]}</h2><div class="grid">{cells}</div>')
    html = (
        "<!doctype html><meta charset=utf-8><title>Category icons</title><style>"
        "body{margin:0;padding:24px;background:#F7F3EC;font:13px -apple-system,sans-serif;color:#1C1917}"
        "h2{margin:22px 0 10px;font-size:15px}"
        ".grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:12px}"
        ".cell{background:#fff;border-radius:16px;padding:12px;display:flex;flex-direction:column;gap:8px}"
        ".big svg{width:84px;height:84px}"
        ".row{display:flex;gap:8px}"
        ".badge{display:inline-flex;align-items:center;justify-content:center;width:44px;height:44px;border-radius:14px}"
        ".badge svg{width:22px;height:22px}.dark{background:#1a2540}"
        "small{color:#999}"
        "</style>" + "".join(blocks)
    )
    with open(path, "w") as fh:
        fh.write(html)


if __name__ == "__main__":
    args = sys.argv[1:]
    if "--preview" in args:
        i = args.index("--preview")
        preview(args[i + 1])
        del args[i:i + 2]
    if args:
        cats, subs = load_taxonomy()
        os.makedirs(args[0], exist_ok=True)
        for s in subs:
            with open(os.path.join(args[0], f"{s['id']}.svg"), "w") as fh:
                fh.write(svg(s["id"], cats[s["category"]]["color"] if "--hex" in sys.argv else "currentColor"))
