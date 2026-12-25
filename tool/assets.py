"""Makes assets/ and lib/kit.dart, so that phones never parse SVG, and the pictures of the launcher icon.

usage: bun tool/art.ts WEB > art.json && python3 tool/assets.py WEB art.json INSTRUMENT_SANS.ttf ROBOTO_CONDENSED_BOLD.ttf
"""

import io
import json
import math
import random
import re
import struct
import sys
import wave
from pathlib import Path

import cairo
import gi
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
from PIL import Image

gi.require_version("Rsvg", "2.0")
from gi.repository import Rsvg  # noqa: E402

web, art_file, sans, condensed = (Path(a) for a in sys.argv[1:5])
root = Path(__file__).parent.parent
out = root / "assets"
art = json.loads(art_file.read_text())

CUFFS = "M10 142 L70 170 L64 186 L4 158Z M290 142 L230 170 L236 186 L296 158Z"
SEAMS = "M78 46 C78 80 80 110 78 138 M222 46 C222 80 220 110 222 138"


def draw(view: str, width: int, height: int, body: str) -> Image.Image:
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{view}" width="{width}" height="{height}">{body}</svg>'
    svg = re.sub(r"hsl\((\d+) (\d+)% (\d+)%\)", r"hsl(\1,\2%,\3%)", svg)
    handle = Rsvg.Handle.new_from_data(svg.encode())
    surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, width, height)
    box = Rsvg.Rectangle()
    box.x, box.y, box.width, box.height = 0, 0, width, height
    handle.render_document(cairo.Context(surface), box)
    data = io.BytesIO()
    surface.write_to_png(data)
    return Image.open(data).convert("RGBA")


def save(image: Image.Image, name: str, **how) -> None:
    path = out / name
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, "WEBP", method=6, **how)


def shirts() -> None:
    body, left, right = (art["shirt"][k] for k in ("body", "left", "right"))
    for name, j in art["jerseys"].items():
        shade = "".join(f'<stop offset="{at}" stop-opacity="{o}"/>' for at, o in ((0, 0.26), (0.27, 0), (0.72, 0), (1, 0.28)))
        save(
            draw(
                "14 24 272 310",
                240,
                274,
                f'<defs><clipPath id="c"><path d="{body}"/></clipPath><linearGradient id="g">{shade}</linearGradient></defs>'
                f'<g clip-path="url(#c)"><path d="{body}" fill="{j["base"]}"/>{j["art"]}'
                f'<path d="{left}" fill="{j["base"]}"/><path d="{right}" fill="{j["base"]}"/><path d="{CUFFS}" fill="{j["cuff"]}"/>'
                f'<path d="{SEAMS}" fill="none" stroke="{j["trim"]}" stroke-width="3"/><path d="{body}" fill="url(#g)"/></g>'
                f'<path d="M112 34 C124 52 176 52 188 34 L196 37 C182 66 118 66 104 37Z" fill="{j["trim"]}"/>'
                f'<path d="M112 34 C126 28 174 28 188 34 C176 52 124 52 112 34Z" opacity=".5"/>'
                f'<path d="{body}" fill="none" stroke="#0b1020" stroke-opacity=".3" stroke-width="2"/>',
            ),
            f"shirts/{name}.webp",
            quality=82,
        )


def mask(image: Image.Image) -> Image.Image:
    """White, as opaque as the drawing is light: the app paints it in the colour it needs."""
    light = Image.composite(image.convert("L"), Image.new("L", image.size), image.getchannel("A"))
    white = Image.new("RGBA", image.size, "white")
    white.putalpha(light)
    return white


def emblems() -> None:
    for name, e in art["emblems"].items():
        drawn = e["art"]
        for var, colour in (("disc", "#000"), ("mark", "#fff"), ("accent", "#fff")):
            drawn = re.sub(rf"var\(--emblem-{var}(,(var\([^)]*\)|[^)]*))?\)", colour, drawn)
        assert "var(" not in drawn, name
        body = f'<g stroke-linejoin="round" stroke-linecap="round">{drawn}</g>'
        save(mask(draw("0 0 64 64", 144, 144, body)), f"emblems/{name}.webp", lossless=True)


ROLES = {
    "Batter": '<g transform="rotate(45 12 12)"><rect x="10.5" y="-1.5" width="3" height="10.64" rx="1.5"/><rect x="8.75" y="7.14" width="6.5" height="18.36" rx="2"/></g>',
    "All-rounder": '<g transform="rotate(45 9.5 9.5)"><rect x="8.13" y="-1" width="2.75" height="8.72" rx="1.38"/><rect x="6.75" y="5.72" width="5.5" height="14.28" rx="2"/></g><circle cx="18.25" cy="18.25" r="4.25"/>',
    "pace": '<circle cx="16.5" cy="12" r="7"/><rect x="0.5" y="6.25" width="7" height="2.5" rx="1.25"/><rect x="3" y="10.75" width="4.5" height="2.5" rx="1.25"/><rect x="0.5" y="15.25" width="7" height="2.5" rx="1.25"/>',
    "spin": '<circle cx="12" cy="17" r="5.75"/><path d="M3.53 11.15A7.5 7.5 0 0 1 18.15 8.22" fill="none" stroke="#fff" stroke-width="2.5" stroke-linecap="round"/><path d="M19.28 11.32L15.42 8.89L20.68 6.98Z" stroke="#fff" stroke-width="1.25" stroke-linejoin="round"/>',
    "Keeper": "".join(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}"/>' for x, y, w, h, r in ((4.25, 7, 3.5, 16, 1), (10.25, 7, 3.5, 16, 1), (16.25, 7, 3.5, 16, 1), (4.25, 3, 7, 2.5, 1.25), (12.75, 3, 7, 2.5, 1.25))),
}


TABS = {
    "join": '<path d="M8.5 4.75H7A2.25 2.25 0 0 0 4.75 7v11.5A2.25 2.25 0 0 0 7 20.75h10a2.25 2.25 0 0 0 2.25-2.25V7A2.25 2.25 0 0 0 17 4.75h-1.5M8.75 13.25l2.5 2.5 4.25-4.75"/><rect x="8.5" y="3" width="7" height="3.5" rx="1"/>',
    "auction": '<g transform="rotate(42 12 12)"><rect x="7" y="2" width="10" height="6" rx="1.5"/><path d="M12 8v13.5"/></g><path d="M13.5 20.75h7"/>',
    "players": '<path d="M8.25 7.25a3.75 3.75 0 0 1 7.5 0M8.25 7.25h10.25M8.25 7.25V8.5a3.75 3.75 0 0 0 7.5 0V7.25M4.75 20.75V20a4.5 4.5 0 0 1 4.5-4.5h5.5a4.5 4.5 0 0 1 4.5 4.5v.75"/>',
    "squads": '<path d="M8.75 3.75 3.5 6.5l1.75 4.5 2.5-.75v10.5h8.5V10.25l2.5.75 1.75-4.5-5.25-2.75L12 7.75Z"/>',
    "chat": '<path d="M12 4.25c-4.7 0-8.5 3.1-8.5 7 0 2.1 1.1 4 2.9 5.25L5.75 20.25l3.9-2.2c.75.15 1.55.2 2.35.2 4.7 0 8.5-3.1 8.5-7s-3.8-7-8.5-7ZM8.25 11.25h.01M12 11.25h.01M15.75 11.25h.01"/>',
}


def icons() -> None:
    for name, body in TABS.items():
        line = f'<g fill="none" stroke="#fff" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">{body}</g>'
        save(draw("0 0 24 24", 84, 84, line), f"icons/{name}.webp", lossless=True)
    for name, body in ROLES.items():
        save(draw("0 0 24 24", 120, 120, f'<g fill="#fff">{body}</g>'), f"icons/{name}.webp", lossless=True)


def mark() -> None:
    """tool/mark.svg inside the app, as the launcher's icon and on the iPhone's start screen. Android from 8 on draws its icon from
    res/drawable/ic_*.xml, and every Android its start screen from mark.xml there."""
    svg = (root / "tool/mark.svg").read_text()
    body = svg[svg.index(">") + 1 : svg.rindex("</svg>")]
    save(draw("0 0 64 64", 264, 264, body), "mark.webp", lossless=True)
    res = root / "android/app/src/main/res"
    for density, size in (("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)):
        draw("0 0 64 64", size, size, body).save(res / f"mipmap-{density}/ic_launcher.png", optimize=True)
    # iOS cuts the corners itself and takes no transparency.
    square = body.replace(' rx="16"', "")
    for path in (root / "ios/Runner/Assets.xcassets/AppIcon.appiconset").glob("*.png"):
        points, times = re.fullmatch(r"Icon-App-([\d.]+)x[\d.]+@(\d)x", path.stem).groups()
        size = round(float(points) * int(times))
        draw("0 0 64 64", size, size, square).convert("RGB").save(path, optimize=True)
    # The start screen, as large as in drawable/mark.xml, and like there before the ball comes: the stumps stand.
    sky = body[: body.index("<path")]
    wicket = "".join(
        f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{min(w, h) / 2}"/>'
        for x, y, w, h in ((26, 26, 5, 28), (33.5, 25, 5, 29), (41, 26, 5, 28), (24.5, 21.4, 11, 3.6), (36.5, 21.4, 11, 3.6))
    )
    start = f'<g transform="translate(67.2 67.2) scale(2.4)">{sky}<g fill="#3a1838" transform="translate(3.6 0)">{wicket}</g></g>'
    for times, name in enumerate(("", "@2x", "@3x"), 1):
        path = root / f"ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage{name}.png"
        draw("0 0 288 288", 288 * times, 288 * times, start).save(path, optimize=True)


RATE = 16000


def tone(hz: float, long: float, level: float, at: float = 0, shape: str = "sine"):
    for i in range(int(long * RATE)):
        t = i / RATE
        level_now = level * t / 0.008 if t < 0.008 else level * (0.0001 / level) ** ((t - 0.008) / (long - 0.008))
        turn = hz * t % 1
        yield int(at * RATE) + i, level_now * (math.sin(turn * math.tau) if shape == "sine" else 4 * abs(turn - 0.5) - 1)


def clap(long: float, level: float, at: float):
    before = 0.0
    for i in range(int(long * RATE)):
        now = random.uniform(-1, 1)
        yield int(at * RATE) + i, level * (0.0001 / level) ** (i / RATE / long) * (now - before)
        before = now


def gavel():
    with wave.open(str(web / "src/auction/gavel.wav")) as w:
        rate, data = w.getframerate(), w.readframes(w.getnframes())
    samples = struct.unpack(f"<{len(data) // 2}h", data)
    for i in range(len(samples) * RATE // rate):
        yield i, samples[i * rate // RATE] / 32768 / 3


def sounds() -> None:
    """The web game's auction sounds. The gavel is a recording by Joseph Sardin, CC0."""
    random.seed(1)
    every = {
        "lot": [tone(392, 0.12, 0.07, 0, "tri"), tone(523, 0.18, 0.07, 0.11, "tri")],
        "bid": [tone(880, 0.09, 0.07, 0, "tri")],
        "own": [tone(660, 0.1, 0.1), tone(990, 0.15, 0.08, 0.09)],
        "outbid": [tone(520, 0.13, 0.12, 0, "tri"), tone(340, 0.18, 0.11, 0.12, "tri")],
        "tick": [clap(0.045, 0.08, 0)],
        "sold": [gavel(), *(clap(0.11, 0.055, 0.12 + i * 0.055) for i in range(6))],
        "unsold": [gavel()],
    }
    (out / "sounds").mkdir(parents=True, exist_ok=True)
    for name, parts in every.items():
        mixed: dict[int, float] = {}
        for part in parts:
            for at, value in part:
                mixed[at] = mixed.get(at, 0) + value
        samples = [int(max(-1, min(1, 3 * mixed.get(i, 0))) * 32767) for i in range(max(mixed) + 1)]
        with wave.open(str(out / f"sounds/{name}.wav"), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(struct.pack(f"<{len(samples)}h", *samples))


def fonts() -> None:
    (out / "fonts").mkdir(parents=True, exist_ok=True)
    letters = [*range(0x20, 0x7F), *range(0xA0, 0x180), 0x20B9, *range(0x2010, 0x2027), 0x2212]
    for path, name in ((sans, "InstrumentSans"), (condensed, "RobotoCondensed")):
        font = TTFont(path)
        if "fvar" in font:
            font = instancer.instantiateVariableFont(font, {"wdth": 100})
        options = subset.Options(layout_features=["kern", "liga", "tnum", "mark", "mkmk"], hinting=False)
        cut = subset.Subsetter(options)
        cut.populate(unicodes=letters)
        cut.subset(font)
        font.save(out / f"fonts/{name}.ttf")


def kit() -> None:
    def colour(text: str) -> str:
        text = text.lstrip("#")
        return "0xff" + (text if len(text) == 6 else "".join(c * 2 for c in text))

    grounds = re.findall(r"name: '([^']+)', location: '([^']+)', pitch: '(\w+)'", (web / "src/art/grounds.ts").read_text())
    lines = [
        "/// The jerseys, emblems and home grounds a team can choose, by the names the server knows. Made by tool/assets.py.",
        "library;",
        "",
        "typedef Jersey = ({String name, int base, int trim, int text, int cuff});",
        "",
        "const jerseys = <String, Jersey>{",
        *(
            f"  '{i}': (name: '{j['name']}', " + ", ".join(f"{k}: {colour(j[k])}" for k in ("base", "trim", "text", "cuff")) + "),"
            for i, j in art["jerseys"].items()
        ),
        "};",
        "",
        "/// Each emblem with the colour of its disc.",
        "const emblems = <String, int>{",
        *(f"  '{i}': {colour(e['disc'])}," for i, e in art["emblems"].items()),
        "};",
        "",
        "const grounds = <({String name, String place, String pitch})>[",
        *(f"  (name: '{n}', place: '{p}', pitch: '{k}')," for n, p, k in grounds),
        "];",
    ]
    (root / "lib/kit.dart").write_text("\n".join(lines) + "\n")


shirts()
emblems()
icons()
mark()
sounds()
fonts()
kit()
