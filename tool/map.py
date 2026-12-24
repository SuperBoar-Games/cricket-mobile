"""Makes assets/map/, the islands of the home page and the crown of tool/crown.png and crown_open.png.

usage: bun tool/art.ts WEB > art.json && python3 tool/map.py art.json
"""

import io
import json
import math
import random
import re
import sys
from pathlib import Path

import cairo
import gi
from PIL import Image

gi.require_version("Rsvg", "2.0")
from gi.repository import Rsvg  # noqa: E402

out = Path(__file__).parent.parent / "assets/map"
art = json.loads(Path(sys.argv[1]).read_text())

SCALE = 3  # pixels for one of the 390 units a phone is wide


def save(name: str, view: str, width: int, height: int, body: str) -> None:
    svg = (
        '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" '
        f'viewBox="{view}" width="{width}" height="{height}">{body}</svg>'
    )
    svg = re.sub(r"hsl\((\d+) (\d+)% (\d+)%\)", r"hsl(\1,\2%,\3%)", svg)
    surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, width, height)
    box = Rsvg.Rectangle()
    box.x, box.y, box.width, box.height = 0, 0, width, height
    Rsvg.Handle.new_from_data(svg.encode()).render_document(cairo.Context(surface), box)
    data = io.BytesIO()
    surface.write_to_png(data)
    path = out / f"{name}.webp"
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.open(data).convert("RGBA").save(path, "WEBP", method=6, quality=82)


def coast(rx: float, ry: float, seed: int) -> str:
    """A closed line of soft bends around 0, 0."""
    r, points = random.Random(seed), []
    for i in range(11):
        a, q = math.tau * i / 11, 1 + r.uniform(-0.16, 0.16)
        points.append((rx * q * math.cos(a), ry * q * math.sin(a)))
    middle = [((a[0] + b[0]) / 2, (a[1] + b[1]) / 2) for a, b in zip(points, points[1:] + points[:1])]
    bends = "".join(f"Q{a[0]:.1f} {a[1]:.1f} {m[0]:.1f} {m[1]:.1f}" for a, m in zip(points, middle))
    return f"M{middle[-1][0]:.1f} {middle[-1][1]:.1f}{bends}Z"


def island(name: str, land: dict[str, str], rx: float, ry: float, seed: int, half: tuple[int, int]) -> None:
    line, w, h = coast(rx, ry, seed), rx * 2.5, ry * 2.5
    body = (
        f'<path d="{line}" fill="none" stroke="#5fb3c4" stroke-opacity=".28" stroke-width="22" stroke-linejoin="round"/>'
        f'<path d="{line}" transform="translate(0 9)" fill="#08283a"/><path d="{line}" transform="translate(0 6)" fill="#a77f45"/>'
        f'<path d="{line}" fill="#f3dfb0" stroke="#f3dfb0" stroke-width="7"/><clipPath id="coast"><path d="{line}"/></clipPath>'
        f'<g clip-path="url(#coast)"><svg x="{-w / 2}" y="{-h / 2}" width="{w}" height="{h}" viewBox="76 154 148 168" '
        f'preserveAspectRatio="xMidYMid slice"><path fill="{land["base"]}" d="M-400 -400H700V345H-400Z"/>{land["art"]}</svg></g>'
    )
    x, y = half
    save(name, f"{-x} {-y} {2 * x} {2 * y}", 2 * x * SCALE, 2 * y * SCALE, body)


def main() -> None:
    # The order of the regions decides their coasts.
    for i, (region, land) in enumerate(art["lands"].items()):
        island(region, land, 38, 33, i * 7 + 3, (60, 56))
    island("friendly", art["jerseys"]["nomads"], 82, 36, 91, (110, 60))
    for name in ("crown", "crown_open"):
        crown = Image.open(Path(__file__).parent / f"{name}.png").resize((180, 168), Image.LANCZOS)
        crown.save(out / f"{name}.webp", "WEBP", method=6, quality=82)


main()
