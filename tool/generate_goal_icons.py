"""Generates the icons a user picks for a goal, as flutter_svg-safe SVG.

    python3 tool/generate_goal_icons.py assets/icons/goals
    python3 tool/generate_goal_icons.py --preview PATH.html
    python3 tool/generate_goal_icons.py --meta        # slug,islamic,label,name (for goal_icon.dart)

Same family as the Home feature icons (`generate_feature_icons.py`) and the
category icons (`generate_category_icons.py`): a 24-unit grid, a rounded 1.6
stroke, a soft tint of the accent behind it and one solid detail, all in
`currentColor` so the app themes each glyph per tile and per light/dark mode.

Two groups, because the picker has two tabs:

  Islamic     hajj (the Kaaba)      umrah (tawaf round the Kaaba)
              nikah (two rings, a khatam gem)   qurbani (the ram)
              zakat (the mizan)     waqf (a well: sadaqah jariyah)
              masjid                eid (the fanous lantern)
              newborn (aqiqah: a cradle under a star)   quran (on its rehal)
  Everyday    emergency  home  car  education  travel  business  retirement
              health  tech  family  debt_free  rainy_day  savings  gold

The Islamic touch follows the category icons' rule: carried by the subject
where there is one (a Kaaba, a ram, a well) and by a pointed arch or khatam
where there is not, never stacked on. No bells or chimes, no gift boxes, no
confetti; nothing that reads as a sticker.

No filters, masks, text, dashes or CSS: only paths, basic shapes, groups and
transforms, so one file renders identically in Figma (createNodeFromSvg) and
Flutter (flutter_svg).
"""
import json, math, os, sys

sys.path.insert(0, os.path.dirname(__file__))
from generate_feature_icons import TINT, SOLID, f, star8, crescent, zakat as _zakat  # noqa: E402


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


def arch_door(cx, bottom, w, h):
    """A pointed-arch doorway, `w` wide and `h` tall, as a closed path."""
    x0, x1 = cx - w / 2, cx + w / 2
    s = bottom - h + w * 0.62
    return (
        f"M{f(x0)} {f(bottom)} V{f(s)} "
        f"C{f(x0)} {f(s - 1.6)} {f(cx - 1.0)} {f(bottom - h + 0.9)} {f(cx)} {f(bottom - h)} "
        f"C{f(cx + 1.0)} {f(bottom - h + 0.9)} {f(x1)} {f(s - 1.6)} {f(x1)} {f(s)} "
        f"V{f(bottom)} Z"
    )


# ── Islamic ────────────────────────────────────────────────────────────────
def hajj():
    # the Kaaba: a cube, its gold band, its door; a khatam on the kiswa
    return (
        P("M4.8 5.4 H19.2 V20.6 H4.8 Z", TINT)
        + P("M4.8 9.6 H19.2")
        + P(arch_door(15.2, 20.6, 3.8, 5.6), SOLID)
        + P(star8(9.2, 15.2, 2.4), SOLID)
    )


def umrah():
    # tawaf: the circuit round the Kaaba, one pilgrim on the ring
    return (
        C(12, 12, 9.2, TINT)
        + P("M8.8 8.8 H15.2 V15.2 H8.8 Z", TINT)
        + P("M8.8 10.9 H15.2", 'stroke-width="1.3"')
        + P("M10.2 15.2 V13.4 C10.2 12.9 10.6 12.5 11 12.2 C11.4 12.5 11.8 12.9 11.8 13.4 V15.2 Z", SOLID)
        + C(18.6, 5.4, 1.35, SOLID)
    )


def nikah():
    # two rings joined, a khatam as the stone
    return (
        C(9.1, 14.6, 5.1, TINT)
        + C(14.9, 14.6, 5.1, TINT)
        + P(star8(12, 5.2, 2.7), SOLID)
    )


def qurbani():
    # a ram, face on, its horns curled (Ibrahim's sacrifice)
    return (
        P("M9 6.6 H15 C15.8 11 15 14.8 12 20.2 C9 14.8 8.2 11 9 6.6 Z", TINT)
        + P("M8.8 7.4 C4.2 5.8 2.4 11 5.4 12.8 C7.6 14 8.8 12 7.4 10.8")
        + P("M15.2 7.4 C19.8 5.8 21.6 11 18.6 12.8 C16.4 14 15.2 12 16.6 10.8")
        + C(10.6, 11.2, 0.75, SOLID)
        + C(13.4, 11.2, 0.75, SOLID)
        + P("M11 17 H13", 'stroke-width="1.3"')
    )


def zakat():
    return _zakat()


def waqf():
    # a well with a pointed-arch roof: sadaqah jariyah, giving that keeps giving
    return (
        P("M4.8 14.4 H19.2 V20.4 H4.8 Z", TINT)
        + P("M7.4 14.4 V7.6 M16.6 14.4 V7.6")
        + P("M4.6 7.8 C8 7 11 5.2 12 2.8 C13 5.2 16 7 19.4 7.8")
        + P("M12 5.6 V10")
        + P(rr(10.4, 10, 3.2, 2.8, 0.8), SOLID)
        + P("M8 17.4 C9.3 16.4 10.6 18.4 12 17.4 C13.4 16.4 14.7 18.4 16 17.4")
    )


def masjid():
    # dome and minaret under a crescent; a pointed-arch door
    return (
        P("M3.8 20.6 V14.4 C3.8 10.4 7 8 10.4 7 C13.8 8 17 10.4 17 14.4 V20.6 Z", TINT)
        + P(arch_door(10.4, 20.6, 4.2, 6.2), SOLID)
        + P(crescent(10.4, 4.1, 2.1, 1.75, 0.9, -0.3), SOLID)
        + P("M18.6 20.6 V11.6 L19.9 9 L21.2 11.6 V20.6 Z", TINT)
        + P("M19.9 9 V6.8")
    )


def eid():
    # the fanous, Ramadan's lantern, a khatam lit inside
    return (
        P("M12 2.2 V4.4")
        + P("M8.8 4.7 H15.2 L14.3 6.9 H9.7 Z", TINT)
        + P("M9.7 6.9 C6.8 9.5 6.8 14 8.8 17 H15.2 C17.2 14 17.2 9.5 14.3 6.9", TINT)
        + P(star8(12, 11.8, 2.6), SOLID)
        + P("M9.2 17.4 H14.8 L13.8 19.6 H10.2 Z", TINT)
        + P("M12 19.8 V22")
    )


def newborn():
    # a hooded cradle under a single star: a child on the way (aqiqah)
    return (
        P("M4.5 11.8 H19.5 C19.5 16.2 16.2 19 12 19 C7.8 19 4.5 16.2 4.5 11.8 Z", TINT)
        + P("M4.5 11.8 C4.5 8 7.2 5.6 10.8 5.4 V11.8", TINT)
        + P("M5 21.4 C8 20.2 16 20.2 19 21.4")
        + P(star8(17.4, 6.2, 2.3), SOLID)
    )


def quran():
    # the Book open on its rehal
    return (
        P("M12 7.4 C9.6 5.9 6.6 5.9 4 6.9 V15.2 C6.6 14.2 9.6 14.2 12 15.7 C14.4 14.2 17.4 14.2 20 15.2 V6.9 C17.4 5.9 14.4 5.9 12 7.4 Z", TINT)
        + P("M12 7.4 V15.7")
        + P("M7 21 L12 16.8 L17 21")
        + P(star8(12, 3, 1.5), SOLID)
    )


# ── Everyday ───────────────────────────────────────────────────────────────
def emergency():
    # a shield with a pointed top and a khatam: kept safe
    return (
        P("M12 2.8 C14.5 4.6 17.2 5.2 19.5 5.4 V11.4 C19.5 16 16 19.6 12 21.2 C8 19.6 4.5 16 4.5 11.4 V5.4 C6.8 5.2 9.5 4.6 12 2.8 Z", TINT)
        + P(star8(12, 11.6, 3.4), SOLID)
    )


def home():
    # a house whose door is a pointed arch
    return (
        P("M5 10.4 V20.5 H19 V10.4 L12 4.2 Z", TINT)
        + P("M3 11.4 L12 3.4 L21 11.4")
        + P(arch_door(12, 20.5, 4.2, 6.6), SOLID)
    )


def car():
    return (
        P("M3.4 16 V13.2 C3.4 12.2 4 11.5 5 11.3 L7 7.9 C7.4 7.3 8 6.9 8.8 6.9 H14.8 C15.6 6.9 16.2 7.3 16.6 7.9 L18.6 11.3 C19.8 11.5 20.6 12.2 20.6 13.2 V16 Z", TINT)
        + P("M8.4 11.2 L9.7 8.7 H14 L15.4 11.2 Z")
        + C(7.6, 16.6, 2, SOLID)
        + C(16.4, 16.6, 2, SOLID)
    )


def education():
    # a mortarboard with a khatam on its crown
    return (
        P("M2.5 9.6 L12 5 L21.5 9.6 L12 14.2 Z", TINT)
        + P("M6.6 11.8 V15.8 C6.6 17.3 9 18.6 12 18.6 C15 18.6 17.4 17.3 17.4 15.8 V11.8")
        + P("M21.5 9.6 V15.4")
        + P(star8(12, 9.6, 1.9), SOLID)
        + C(21.5, 16.2, 0.9, SOLID)
    )


def travel():
    # a suitcase, its clasp a khatam
    return (
        P(rr(3.8, 8, 16.4, 12.4, 2.6), TINT)
        + P("M9 8 V6.3 C9 5.5 9.5 5 10.3 5 H13.7 C14.5 5 15 5.5 15 6.3 V8")
        + P("M3.8 13.4 H20.2")
        + P(star8(12, 13.4, 2), SOLID)
    )


def business():
    # a shop with a scalloped awning and an arched door
    return (
        P("M5.2 4.6 H18.8 L20.5 9.6 Q17.7 13.4 14.8 9.6 Q12 13.4 9.2 9.6 Q6.3 13.4 3.5 9.6 Z", TINT)
        + P("M5 11.6 V20.6 H19 V11.6")
        + P(arch_door(12, 20.6, 4, 6), SOLID)
    )


def retirement():
    # a date palm: rest under it, and it feeds you (Maryam 19:25)
    return (
        P("M5.6 21 C8 19.4 16 19.4 18.4 21 Z", TINT)
        + P("M12.6 20.4 C12.9 16 12.4 12 12 9")
        + P("M12 9 C9.4 7.9 6.6 8.5 4.6 10.8")
        + P("M12 9 C10.4 6 7.7 4.6 4.8 5.2")
        + P("M12 9 C14.6 7.9 17.4 8.5 19.4 10.8")
        + P("M12 9 C13.6 6 16.3 4.6 19.2 5.2")
        + P("M12 9 V3.8")
        + C(10.6, 11.2, 0.95, SOLID)
        + C(13.6, 11.6, 0.95, SOLID)
    )


def health():
    return (
        P("M12 20.5 C5 15.8 3.2 12.4 3.2 9.2 C3.2 6.6 5.2 4.8 7.5 4.8 C9.4 4.8 11.2 5.9 12 7.6 C12.8 5.9 14.6 4.8 16.5 4.8 C18.8 4.8 20.8 6.6 20.8 9.2 C20.8 12.4 19 15.8 12 20.5 Z", TINT)
        + P("M6.6 12 H9.6 L11 9.6 L13 14.4 L14.4 12 H17.4")
    )


def tech():
    # a laptop, a khatam on the screen
    return (
        P(rr(5, 4.8, 14, 10.4, 1.8), TINT)
        + P("M2.8 18.4 H21.2")
        + P("M4 18.4 L5 15.2 M20 18.4 L19 15.2")
        + P(star8(12, 10, 2.3), SOLID)
    )


def family():
    return (
        C(5.7, 7.4, 2.2, TINT)
        + P("M2.4 19.4 V16.8 C2.4 14.8 3.8 13.4 5.7 13.4 C7.6 13.4 9 14.8 9 16.8 V19.4")
        + C(18.3, 7.4, 2.2, TINT)
        + P("M15 19.4 V16.8 C15 14.8 16.4 13.4 18.3 13.4 C20.2 13.4 21.6 14.8 21.6 16.8 V19.4")
        + C(12, 12.2, 1.5, SOLID)
        + P("M10.9 19.8 V18.4 C10.9 17.6 11.4 17 12 17 C12.6 17 13.1 17.6 13.1 18.4 V19.8")
    )


def debt_free():
    # a settled ledger: the amana is fulfilled
    return (
        P("M6 3.4 H15.4 L19 7 V20.6 H6 Z", TINT)
        + P("M15.4 3.4 V7 H19")
        + P("M8.8 11.2 H15.6 M8.8 14.2 H12.6")
        + P("M9.2 18 L11.2 20 L15.6 15.4", 'stroke-width="1.9"')
    )


def rainy_day():
    # an umbrella with a pointed canopy: saved for the rain
    return (
        P("M3.4 12.4 C3.4 7.6 7.4 4.6 12 3 C16.6 4.6 20.6 7.6 20.6 12.4 C19.4 11.3 17.6 11.3 16.6 12.4 C15.5 11.3 13.1 11.3 12 12.4 C10.9 11.3 8.5 11.3 7.4 12.4 C6.4 11.3 4.6 11.3 3.4 12.4 Z", TINT)
        + P("M12 12.4 V18.2 C12 19.9 9.8 20.3 9 19")
        + C(16.6, 17.2, 0.8, SOLID)
        + C(19.2, 15.8, 0.8, SOLID)
        + C(5.6, 17.6, 0.8, SOLID)
    )


def savings():
    # a jar with a coin and its crescent: general savings
    return (
        P("M8 6.2 C6.6 7.4 6.2 8.4 6.2 10 V18.6 C6.2 19.9 7.2 20.8 8.5 20.8 H15.5 C16.8 20.8 17.8 19.9 17.8 18.6 V10 C17.8 8.4 17.4 7.4 16 6.2 Z", TINT)
        + P(rr(7.2, 3.2, 9.6, 3, 1.1), SOLID)
        + C(12, 15.8, 2.7)
        + P(crescent(12, 15.8, 1.45, 1.2, 0.55, -0.2), SOLID)
    )


def gold():
    # three bars of gold, stacked
    return (
        P("M3.4 19.8 L4.8 15.2 H10.8 L12.2 19.8 Z", TINT)
        + P("M11.8 19.8 L13.2 15.2 H19.2 L20.6 19.8 Z", TINT)
        + P("M7.6 14.6 L9 10 H15 L16.4 14.6 Z", TINT)
        + P("M10.2 12.4 H13.8")
    )


ICONS = {
    "hajj": hajj,
    "umrah": umrah,
    "nikah": nikah,
    "qurbani": qurbani,
    "zakat": zakat,
    "waqf": waqf,
    "masjid": masjid,
    "eid": eid,
    "newborn": newborn,
    "quran": quran,
    "emergency": emergency,
    "home": home,
    "car": car,
    "education": education,
    "travel": travel,
    "business": business,
    "retirement": retirement,
    "health": health,
    "tech": tech,
    "family": family,
    "debt_free": debt_free,
    "rainy_day": rainy_day,
    "savings": savings,
    "gold": gold,
}

# (islamic, picker label, suggested goal name). The suggested name fills the
# name field when an icon is picked and the field is still empty.
META = {
    "hajj": (True, "Hajj", "Hajj fund"),
    "umrah": (True, "Umrah", "Umrah fund"),
    "nikah": (True, "Nikah", "Nikah & mahr"),
    "qurbani": (True, "Qurbani", "Qurbani"),
    "zakat": (True, "Zakat", "Zakat"),
    "waqf": (True, "Waqf", "Waqf & sadaqah jariyah"),
    "masjid": (True, "Masjid", "Masjid donation"),
    "eid": (True, "Eid", "Eid & Ramadan"),
    "newborn": (True, "Newborn", "Aqiqah & new baby"),
    "quran": (True, "Quran", "Islamic studies"),
    "emergency": (False, "Emergency", "Emergency fund"),
    "home": (False, "Home", "Home"),
    "car": (False, "Car", "Car"),
    "education": (False, "Education", "Education"),
    "travel": (False, "Travel", "Trip"),
    "business": (False, "Business", "Business"),
    "retirement": (False, "Retirement", "Retirement"),
    "health": (False, "Health", "Health"),
    "tech": (False, "Tech", "New device"),
    "family": (False, "Family", "Family"),
    "debt_free": (False, "Debt-free", "Debt-free"),
    "rainy_day": (False, "Rainy day", "Rainy-day fund"),
    "savings": (False, "Savings", "Savings"),
    "gold": (False, "Gold", "Gold"),
}

# Accent each icon is drawn for in light mode (preview + Figma import only; the
# app passes the theme colour at runtime). Islamic icons lean on the brand blue,
# gold and violet; everyday ones spread across the palette.
ACCENTS = {
    "hajj": "#1D4ED8", "umrah": "#1D4ED8", "nikah": "#7C3AED", "qurbani": "#C4962A",
    "zakat": "#0D9488", "waqf": "#0D9488", "masjid": "#1D4ED8", "eid": "#C4962A",
    "newborn": "#7C3AED", "quran": "#C4962A",
    "emergency": "#DC2626", "home": "#1D4ED8", "car": "#0D9488", "education": "#7C3AED",
    "travel": "#0D9488", "business": "#C4962A", "retirement": "#0D9488", "health": "#DC2626",
    "tech": "#1D4ED8", "family": "#7C3AED", "debt_free": "#0D9488", "rainy_day": "#1D4ED8",
    "savings": "#C4962A", "gold": "#C4962A",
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
        islamic, label, _ = META[n]
        cells.append(
            f'<div class="cell"><div class="big" style="color:{c}">{svg(n)}</div>'
            f'<div class="row">'
            f'<span class="badge" style="color:{c};background:{c}1a;width:52px;height:52px;border-radius:16px">'
            f'<i style="width:26px;height:26px">{svg(n)}</i></span>'
            f'<span class="badge" style="color:{c};background:{c}1a;width:34px;height:34px;border-radius:10px">'
            f'<i style="width:16px;height:16px">{svg(n)}</i></span>'
            f'<span class="badge" style="color:{c};background:#1a2540;width:52px;height:52px;border-radius:16px">'
            f'<i style="width:26px;height:26px">{svg(n)}</i></span>'
            f'</div><b>{label}</b><small>{"Islamic" if islamic else "Everyday"} · {n}</small></div>'
        )
    html = (
        "<!doctype html><meta charset=utf-8><style>"
        "body{margin:0;padding:24px;background:#F7F3EC;font:13px -apple-system,sans-serif;color:#1C1917}"
        ".grid{display:grid;grid-template-columns:repeat(6,1fr);gap:14px;max-width:1240px}"
        ".cell{background:#fff;border-radius:18px;padding:14px;display:flex;flex-direction:column;gap:10px;align-items:flex-start}"
        ".big svg{width:112px;height:112px}.big{background:repeating-linear-gradient(45deg,#fafafa,#fafafa 8px,#fff 8px,#fff 16px);border-radius:8px}"
        ".row{display:flex;gap:8px;align-items:center}small{color:#78716C}"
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
    if "--meta" in sys.argv:
        print(json.dumps({n: {"islamic": META[n][0], "label": META[n][1], "name": META[n][2]} for n in ICONS}, indent=2))
    if args:
        out = args[0]
        os.makedirs(out, exist_ok=True)
        for n in ICONS:
            with open(os.path.join(out, f"{n}.svg"), "w") as fh:
                fh.write(svg(n))
