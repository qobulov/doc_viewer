"""Draws the logo for each season and holiday.

    python3 logo.py            # writes the pictures of the app and preview.png

Needs Google Chrome (it renders the SVG) and Pillow. The names and the colours
are the same as in lib/features/look/look.dart; COLORS there follow this file.
"""

import math
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).parent
APP = HERE.parent.parent
RES = APP / "android/app/src/main/res"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

# Top and bottom of the background.
COLORS = {
    "winter": ("#3A6EA8", "#16305A"),
    "spring": ("#4FA583", "#1D5B48"),
    "summer": ("#2BA9BF", "#0D5F78"),
    "autumn": ("#C46A34", "#6B2C18"),
    "new_year": ("#A8283A", "#4A0E1C"),
    "women": ("#BE5C97", "#652356"),
    "navruz": ("#6DAA3C", "#1F6338"),
    "hayit": ("#17705F", "#062F2C"),
    "independence": ("#2C9BD6", "#0B4F86"),
}

# --- Parts, all on a canvas of 108; the launcher may cut outside a circle of 66.


def turn(shape, x, y, size=1.0, angle=0.0):
    return (
        f'<g transform="translate({x} {y}) rotate({angle}) scale({size})">'
        f"{shape}</g>"
    )


def sheet(line, fold):
    """The document: the same in every logo."""
    return f"""
    <path d="M39 30h23l11 11v33a4 4 0 0 1-4 4H39a4 4 0 0 1-4-4V34a4 4 0 0 1 4-4z"
      fill="#000" opacity=".18" transform="translate(0 1.6)"/>
    <path d="M39 30h23l11 11v33a4 4 0 0 1-4 4H39a4 4 0 0 1-4-4V34a4 4 0 0 1 4-4z"
      fill="#fff"/>
    <path d="M62 30l11 11h-8a3 3 0 0 1-3-3z" fill="{fold}"/>
    <g stroke="{line}" stroke-width="2.6" stroke-linecap="round">
      <path d="M41 39h13M41 45.500h19M41 52h9"/></g>"""


def snowflake(color, width=2.0):
    arm = '<path d="M0 0V-12M0 -7l-3.800-3.200M0 -7l3.800-3.200"/>'
    arms = "".join(f'<g transform="rotate({a})">{arm}</g>' for a in range(0, 360, 60))
    return (
        f'<g fill="none" stroke="{color}" stroke-width="{width}" '
        f'stroke-linecap="round" stroke-linejoin="round">{arms}</g>'
    )


def blossom(petal, inner, heart="#F6C945"):
    leaf = f'<path d="M0 0C-5 -3 -5 -10 -1.500 -11L0 -9.600L1.500 -11C5 -10 5 -3 0 0z" fill="{petal}"/>'
    petals = "".join(turn(leaf, 0, 0, 1, a) for a in range(0, 360, 72))
    dots = "".join(
        f'<circle cx="{4.6 * math.sin(math.radians(a)):.2f}" '
        f'cy="{-4.6 * math.cos(math.radians(a)):.2f}" r=".8" fill="{inner}"/>'
        for a in range(0, 360, 72)
    )
    return f'{petals}{dots}<circle r="2.300" fill="{heart}"/>'


def sun(color, core):
    rays = "".join(
        f'<path transform="rotate({a})" d="M0 -11.200V-15" stroke="{color}" '
        'stroke-width="2.600" stroke-linecap="round"/>'
        for a in range(0, 360, 45)
    )
    return f'{rays}<circle r="8.600" fill="{color}"/><circle r="6" fill="{core}"/>'


def maple(color, vein):
    right = [
        (0, -20), (3.4, -13.4), (8, -15.8), (6.6, -6.6), (11.6, -11),
        (13.2, -7.6), (19, -8.6), (17, -3.2), (19.6, -1), (10.4, 6.8),
        (11.4, 10.4), (1.1, 8.8),
    ]
    points = right + [(-x, y) for x, y in reversed(right)]
    path = "M" + "L".join(f"{x} {y}" for x, y in points) + "z"
    return (
        f'<path d="M0 6V19" stroke="{vein}" stroke-width="2" stroke-linecap="round"/>'
        f'<path d="{path}" fill="{color}" stroke="{color}" stroke-width="1.600" stroke-linejoin="round"/>'
        f'<path d="M0 8V-12M0 5L10 -3M0 5L-10 -3" stroke="{vein}" stroke-width="1.100" '
        'stroke-linecap="round" fill="none"/>'
    )


def tulip(petal, middle, stem="#2F8F4E"):
    return f"""
    <path d="M0 0C.6 8 0 14 -1 21" stroke="{stem}" stroke-width="2.200" fill="none" stroke-linecap="round"/>
    <path d="M-.6 19C-8 17 -9.500 9 -9 4C-4 7 -.8 12 -.6 19z" fill="{stem}"/>
    <path d="M-.6 19C6 17 8 10 7.600 6C3 9 -.4 13 -.6 19z" fill="{stem}" opacity=".85"/>
    <path d="M-7 -11C-3.500 -10 3.500 -10 7 -11C9 -3 5.500 2 0 2S-9 -3 -7 -11z" fill="{petal}"/>
    <path d="M0 -13C4.500 -8 4.500 -1 0 2C-4.500 -1 -4.500 -8 0 -13z" fill="{middle}"/>"""


def star(color, points=5, inner=0.42):
    path = []
    for i in range(points * 2):
        r = 1 if i % 2 == 0 else inner
        a = math.pi * i / points
        path.append(f"{r * math.sin(a):.3f} {-r * math.cos(a):.3f}")
    return f'<path d="M{"L".join(path)}z" fill="{color}"/>'


def crescent(color):
    # The outer circle has the radius 10.
    return f'<path d="M4.500 -8.930A10 10 0 1 0 4.500 8.930A8 8 0 1 1 4.500 -8.930z" fill="{color}"/>'


def fir():
    return f"""
    <rect x="-2" y="13" width="4" height="5.500" rx="1" fill="#7A4A2B"/>
    <path d="M0 -4L12 14H-12z" fill="#1E7B4C" stroke="#1E7B4C" stroke-width="2" stroke-linejoin="round"/>
    <path d="M0 -10L9.500 5H-9.500z" fill="#28955E" stroke="#28955E" stroke-width="2" stroke-linejoin="round"/>
    <path d="M0 -16L7 -4H-7z" fill="#34AD70" stroke="#34AD70" stroke-width="2" stroke-linejoin="round"/>
    <circle cx="-4" cy="2" r="1.700" fill="#F6C945"/><circle cx="4.500" cy="3" r="1.700" fill="#E8485C"/>
    <circle cx="0" cy="9.500" r="1.700" fill="#F6C945"/><circle cx="-7" cy="11.500" r="1.700" fill="#E8485C"/>
    <circle cx="7.500" cy="11" r="1.700" fill="#7CC7F2"/><circle cx="1" cy="-5" r="1.500" fill="#E8485C"/>
    {turn(star("#F6C945"), 0, -18, 4.6)}"""


def flag():
    def wave(top, height):
        bottom = top + height
        return (
            f"M-15 {top}C-9 {top - 3.4} -5 {top - 3.4} 0 {top}S9 {top + 3.4} 15 {top}"
            f"V{bottom}C9 {bottom + 3.4} 5 {bottom + 3.4} 0 {bottom}S-9 {bottom - 3.4} -15 {bottom}z"
        )

    # Twelve stars in rows of three, four and five.
    stars = "".join(
        turn(star("#fff"), -6.6 + column * 1.7 + dy, -7.9 + row * 1.7 + wy, 0.66)
        for row, (count, dy) in enumerate([(3, 3.4), (4, 1.7), (5, 0)])
        for column in range(count)
        for wy in [-1.9 + (column * 1.7 + dy) * 0.2]
    )
    return f"""
    <path d="M-15.800 -13V20" stroke="#E9EEF2" stroke-width="2.200" stroke-linecap="round"/>
    <circle cx="-15.800" cy="-14" r="1.800" fill="#F6C945"/>
    <path d="{wave(-11, 7)}" fill="#1EA7DF"/><path d="{wave(-4, 7)}" fill="#fff"/>
    <path d="{wave(3, 7)}" fill="#22A650"/>
    <path d="{wave(-4.45, .9)}" fill="#D8293A"/><path d="{wave(2.55, .9)}" fill="#D8293A"/>
    {turn(crescent("#fff"), -10.6, -9.4, .24)}{stars}"""


def lantern():
    return """
    <path d="M0 -13V-9" stroke="#E2B24A" stroke-width="1.400"/>
    <path d="M-4 -6A4 4 0 0 1 4 -6z" fill="#E2B24A"/>
    <path d="M-5 -6H5L6 0L4.500 7H-4.500L-6 0z" fill="#E2B24A"/>
    <path d="M-3 -4H3L3.800 0L2.800 5H-2.800L-3.800 0z" fill="#FFF1C2"/>
    <path d="M0 -4V5M-3.800 0H3.800" stroke="#E2B24A" stroke-width="1"/>
    <path d="M-3.500 7H3.500L2.500 9.500H-2.500z" fill="#C6922F"/>"""


# --- The logos ---


def drawing(name):
    if name == "winter":
        cap = (
            '<path d="M33.500 35C32 29 37 26.500 42 27.500C46 24.500 54 24.800 58 27C62 26.500 64.500 28.500 64 32'
            "C63 35 60.500 34 59.500 32.800C58.500 36.500 54.500 36.200 53.500 33C52 35 49 35 48 33"
            'C47 38 42.500 38 41.800 34C40 37.500 34.500 38 33.500 35z" fill="#CFE6FA"/>'
            '<path d="M36 31C39 28.500 42 29 44 28.500" stroke="#fff" stroke-width="1.500" fill="none" stroke-linecap="round"/>'
        )
        return (
            sheet("#B9D3EA", "#9CC3E6").replace("M41 39h13", "M41 41h11")
            + cap
            + turn(snowflake("#fff", 5), 64, 66, 1.05, 12)
            + turn(snowflake("#3F8FD2", 2.2), 64, 66, 1.05, 12)
        )
    if name == "spring":
        branch = (
            '<path d="M80 80C72 76 66 70 60 60M70 73.500C70 67 72 62 76 58" stroke="#7B5136" '
            'stroke-width="2.600" fill="none" stroke-linecap="round"/>'
        )
        leaf = '<path d="M0 0C-5 -3 -5 -9 0 -13C5 -9 5 -3 0 0z" fill="#7CC36A"/>'
        return (
            sheet("#C5DED2", "#A5D3BE")
            + branch
            + turn(leaf, 67, 71, 0.75, -70)
            + turn(leaf, 72, 66, 0.6, 70)
            + turn(blossom("#F7A9C4", "#D9517F"), 59, 62, 1.02, 10)
            + turn(blossom("#FBC6D8", "#D9517F"), 74, 57, 0.7, 40)
            + turn(blossom("#F48FB1", "#C2416F"), 72, 74, 0.8, -15)
        )
    if name == "summer":
        waves = (
            '<path d="M35 66c4-3.400 8-3.400 12 0s8 3.400 12 0s8-3.400 14 0v8a4 4 0 0 1-4 4H39a4 4 0 0 1-4-4z" fill="#58C4D8"/>'
            '<path d="M35 71c4-3 8-3 12 0s8 3 12 0s8-3 14 0v3a4 4 0 0 1-4 4H39a4 4 0 0 1-4-4z" fill="#2B9DB8"/>'
        )
        boat = (
            '<path d="M-.7 -12L-.7 0H-8.500z" fill="#F2683C"/><path d="M1 -15L1 0H9.500z" fill="#FF8E5E"/>'
            '<path d="M-10 1.800H11L8 7H-7z" fill="#8A4B2A"/>'
        )
        return (
            turn(sun("#FFC23D", "#FFD873"), 69.5, 37.5, 1.0)
            + sheet("#BFE0E6", "#A5D8E2")
            + waves
            + turn(boat, 60, 64)
        )
    if name == "autumn":
        return (
            sheet("#EBCFBB", "#E9B592")
            + turn(maple("#F2A03A", "#C46A1E"), 40, 74, 0.42, -35)
            + turn(maple("#D9481F", "#8E2A10"), 65, 65, 0.86, 18)
        )
    if name == "new_year":
        return sheet("#EBC4C9", "#E39AA3") + turn(fir(), 64, 62, 0.98)
    if name == "women":
        return (
            sheet("#EBCADF", "#DFA3C8")
            + turn(tulip("#C9438C", "#E268A8"), 57, 63, 0.82, -20)
            + turn(tulip("#8E4FB8", "#AE74D3"), 74, 62, 0.82, 20)
            + turn(tulip("#E8486F", "#F67B98"), 65.5, 58, 1.0)
        )
    if name == "navruz":
        return (
            turn(sun("#FFC83D", "#FFDE80"), 69.5, 37.5, 1.0)
            + sheet("#CFE0BE", "#B4D396")
            + turn(tulip("#C8202F", "#E8404C"), 58, 65, 0.78, -16)
            + turn(tulip("#D32A36", "#F0555D"), 68, 60, 0.98, 8)
        )
    if name == "hayit":
        return (
            sheet("#C3DCD4", "#9FCBBE")
            + turn(crescent("#D99A1E"), 63, 63, 1.4, -28)
            + turn(star("#E9B93F"), 68, 60.5, 5, 10)
            + turn(lantern(), 43.5, 68, 0.62)
        )
    if name == "independence":
        return sheet("#C0DCEC", "#9CCBE6") + turn(flag(), 64, 64, 0.95)
    raise KeyError(name)


def ios_svg(size):
    """iOS shows a message each time an icon changes, so there it is one for the
    whole year: the document with a dot for each season."""
    dots = "".join(
        f'<circle cx="{43.500 + i * 7}" cy="67" r="2.700" fill="{color}"/>'
        for i, color in enumerate(["#4F8FD6", "#EE7FA6", "#F2B632", "#DD6A2C"])
    )
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="18 18 72 72" width="{size}" height="{size}">'
        '<defs><linearGradient id="ios" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#3A6EA8"/>'
        '<stop offset="1" stop-color="#16305A"/></linearGradient></defs>'
        '<rect x="18" y="18" width="72" height="72" fill="url(#ios)"/>'
        f'{sheet("#B9D3EA", "#9CC3E6")}{dots}</svg>'
    )


def write_ios():
    """Xcode makes the other sizes. An icon there may not be transparent."""
    icon = render([ios_svg(1024)], 1024)[0].convert("RGB")
    icon.save(APP / "ios/Runner/Assets.xcassets/AppIcon.appiconset/icon.png", optimize=True)


def svg(name, size, flat=False):
    top, bottom = COLORS[name]
    back = (
        f'<defs><linearGradient id="{name}" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{top}"/>'
        f'<stop offset="1" stop-color="{bottom}"/></linearGradient></defs>'
        f'<rect x="18" y="18" width="72" height="72" rx="17" fill="url(#{name})"/>'
        if flat
        else ""
    )
    box = "18 18 72 72" if flat else "0 0 108 108"
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{box}" width="{size}" '
        f'height="{size}">{back}{drawing(name)}</svg>'
    )


def render(svgs, size):
    """All in one window: starting the browser is the slow part."""
    with tempfile.TemporaryDirectory() as folder:
        page, shot = Path(folder, "p.html"), Path(folder, "p.png")
        page.write_text(
            "<style>body{margin:0;display:flex}svg{flex:none;display:block}</style>"
            + "".join(svgs)
        )
        subprocess.run(
            [CHROME, "--headless", "--disable-gpu", f"--screenshot={shot}",
             f"--window-size={size * len(svgs)},{size}", "--hide-scrollbars",
             "--force-device-scale-factor=1", "--default-background-color=00000000",
             page.as_uri()],
            check=True, capture_output=True,
        )
        wide = Image.open(shot).convert("RGBA")
        return [wide.crop((i * size, 0, (i + 1) * size, size)) for i in range(len(svgs))]


def preview(names):
    """As a launcher shows them: large, and as small as on the home screen."""
    pictures = render([svg(name, 320, flat=True) for name in names], 320)
    out = Image.new("RGB", (5 * 350 + 30, 2 * 440 + 30), "#ECECEC")
    draw = ImageDraw.Draw(out)
    for i, (name, picture) in enumerate(zip(names, pictures)):
        x, y = 30 + i % 5 * 350, 30 + i // 5 * 440
        out.paste(picture, (x, y), picture)
        small = picture.resize((64, 64), Image.LANCZOS)
        out.paste(small, (x, y + 335), small)
        draw.text((x + 80, y + 355), name, fill="#333", font_size=24)
    out.save(HERE / "preview.png")


def write(names):
    look = APP / "assets/look"
    look.mkdir(parents=True, exist_ok=True)
    for folder in ("drawable-xxxhdpi", "drawable", "mipmap-xxxhdpi", "mipmap-anydpi-v26"):
        (RES / folder).mkdir(exist_ok=True)
    fronts = render([svg(name, 648) for name in names], 648)
    flats = render([svg(name, 192, flat=True) for name in names], 192)
    for name, front, flat in zip(names, fronts, flats):
        front.save(look / f"{name}.webp", quality=90, method=6)
        front.resize((432, 432), Image.LANCZOS).save(
            RES / f"drawable-xxxhdpi/logo_{name}.webp", quality=92, method=6
        )
        flat.save(RES / f"mipmap-xxxhdpi/ic_{name}.png", optimize=True)
        top, bottom = COLORS[name]
        (RES / f"drawable/back_{name}.xml").write_text(
            '<shape xmlns:android="http://schemas.android.com/apk/res/android">\n'
            f'    <gradient android:angle="270" android:startColor="{top}" android:endColor="{bottom}"/>\n'
            "</shape>\n"
        )
        (RES / f"mipmap-anydpi-v26/ic_{name}.xml").write_text(
            '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
            f'    <background android:drawable="@drawable/back_{name}"/>\n'
            f'    <foreground android:drawable="@drawable/logo_{name}"/>\n'
            '    <monochrome android:drawable="@drawable/logo_plain"/>\n'
            "</adaptive-icon>\n"
        )


def middle(name):
    """One colour for the splash of Android, which cannot show a gradient."""
    ends = [[int(color[i:i + 2], 16) for i in (1, 3, 5)] for color in COLORS[name]]
    return "#" + "".join(f"{(a + b) // 2:02X}" for a, b in zip(*ends))


def write_styles(names):
    """The app chooses one of these for its next start."""
    styles = "".join(
        f"""    <style name="Splash_{name}" parent="LaunchTheme">
        <item name="android:windowSplashScreenBackground">{middle(name)}</item>
        <item name="android:windowSplashScreenAnimatedIcon">@drawable/logo_{name}</item>
    </style>
"""
        for name in names
    )
    folder = RES / "values-v31"
    folder.mkdir(exist_ok=True)
    (folder / "splash.xml").write_text(
        f'<?xml version="1.0" encoding="utf-8"?>\n<!-- Written by design/logo/logo.py. -->\n<resources>\n{styles}</resources>\n'
    )


if __name__ == "__main__":
    preview(list(COLORS))
    if "--preview" not in sys.argv:
        write(list(COLORS))
        write_styles(list(COLORS))
        write_ios()
