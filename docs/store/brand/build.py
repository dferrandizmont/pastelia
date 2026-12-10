"""Genera el icono de Pastelia y los gráficos de la ficha de Google Play.

Icono: un teléfono de tinta con un fondo de malla pastel en la pantalla, sobre lila
(`icon.svg`; la silueta del icono temático está en `icon-mono.svg`). Los SVG se
renderizan con Chrome headless a 1024 (`renders/icon-*.png`) y de ahí salen todos los
tamaños con Pillow. El featureGraphic sigue usando las tarjetas de la galería, que son
renders del motor real (`render_brand_test.dart`).

Uso (desde cualquier carpeta):
    python docs/store/brand/build.py                # recompone con los renders guardados
    python docs/store/brand/build.py --render-icon  # vuelve a renderizar los SVG (Chrome)
    python docs/store/brand/build.py --render-cards # vuelve a renderizar las tarjetas (Flutter)
    python docs/store/brand/build.py --render       # las dos cosas

Salidas:
    app/android/app/src/main/res/mipmap-*/ic_launcher*.png (+ anydpi-v26/ic_launcher.xml)
    app/ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png (sin transparencia)
    fastlane/metadata/android/{es-ES,en-US}/images/{icon,featureGraphic}.png
Requiere Pillow y numpy (`python`, nunca `python3` en Windows); con --render-icon, Chrome
(variable CHROME si no está en la ruta habitual); con --render-cards, Flutter.
"""
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
APP = ROOT / "app"
RENDERS = HERE / "renders"
RES = APP / "android/app/src/main/res"
ICONSET = APP / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
FASTLANE = ROOT / "fastlane/metadata/android"
FONT = APP / "assets/fonts/BricolageGrotesque.ttf"

# Colores de la dirección Melocotón: crema, tinta y borde tenue.
CREMA = (255, 253, 251)
INK = (58, 47, 43)
HAIRLINE = (234, 227, 222)

# Recetas del catálogo destacado (app/assets/featured.json, semillas 1..24).
def code(n):
    return "m1-%08x-d" % n

# Tarjetas del collage del featureGraphic, por columna (de arriba abajo).
CARD_COLUMNS = [[1, 9, 12], [19, 24, 6], [4, 14, 21], [8, 22, 3]]
CARD_W, CARD_H = 276, 490  # píxeles de render (2x de la tarjeta final)

# Icono: SVG fuente y renders de 1024 que salen de ellos.
LILA = (214, 197, 245)
ICON_SVG = HERE / "icon.svg"
MONO_SVG = HERE / "icon-mono.svg"
ICON_SIZE = 1024


def render_icon():
    """Renderiza icon.svg (completo y sin fondo) e icon-mono.svg con Chrome headless."""
    chrome = os.environ.get("CHROME") or next(
        (p for p in (
            r"C:/Program Files/Google/Chrome/Application/chrome.exe",
            r"C:/Program Files (x86)/Google/Chrome/Application/chrome.exe",
            "google-chrome", "chromium",
        ) if os.path.exists(p) or shutil.which(p)),
        None,
    )
    if not chrome:
        sys.exit("No encuentro Chrome: define CHROME con su ruta.")
    svg = ICON_SVG.read_text(encoding="utf-8")
    fg = re.sub(r'\s*<rect id="fondo"[^>]*/>', "", svg)
    assert fg != svg, "icon.svg ya no tiene el rect id=fondo"
    RENDERS.mkdir(parents=True, exist_ok=True)
    jobs = {"icon-full": (svg, False), "icon-fg": (fg, True), "icon-mono": (MONO_SVG.read_text(encoding="utf-8"), True)}
    tmp = HERE / "_tmp_render"
    tmp.mkdir(exist_ok=True)
    try:
        for name, (text, transparent) in jobs.items():
            src = tmp / f"{name}.svg"
            src.write_text(text, encoding="utf-8")
            out = tmp / f"{name}.png"
            cmd = [chrome, "--headless=new", "--disable-gpu", "--hide-scrollbars",
                   "--force-device-scale-factor=1", f"--window-size={ICON_SIZE},{ICON_SIZE}",
                   f"--screenshot={out}"]
            if transparent:
                cmd.append("--default-background-color=00000000")
            cmd.append(src.resolve().as_uri())
            subprocess.run(cmd, check=True, capture_output=True, timeout=120)
            im = Image.open(out)
            assert im.size == (ICON_SIZE, ICON_SIZE), im.size
            if transparent:
                im = im.convert("RGBA")
                assert im.getchannel("A").getextrema()[0] == 0, f"{name}: sin transparencia"
            else:
                im = im.convert("RGB")
                assert im.getpixel((8, 8)) == LILA, f"{name}: el SVG no se renderizó bien"
            im.save(RENDERS / f"{name}.png", optimize=True)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def render_cards():
    jobs = [f"card-{n:02d}|{code(n)}|{CARD_W}|{CARD_H}" for n in sorted({n for col in CARD_COLUMNS for n in col})]
    test = APP / "test/_brand_render_test.dart"
    shutil.copy(HERE / "render_brand_test.dart", test)
    env = dict(os.environ, BRAND_OUT=str(RENDERS), BRAND_JOBS=",".join(jobs))
    try:
        cmd = ["flutter", "test", "test/_brand_render_test.dart"]
        subprocess.run(cmd, cwd=APP, env=env, check=True)
    finally:
        test.unlink(missing_ok=True)


def load(name, mode="RGB"):
    return Image.open(RENDERS / f"{name}.png").convert(mode)


def rrect_mask(size, box, radius, ss):
    m = Image.new("L", (size * ss, size * ss), 0)
    ImageDraw.Draw(m).rounded_rectangle(
        [round(v * ss) for v in box[:2]] + [round(v * ss) - 1 for v in box[2:]],
        radius=radius * ss,
        fill=255,
    )
    return m.resize((size, size), Image.LANCZOS)


def layer(name, P, V):
    """Capa RGBA P×P con el render `name` (lado 1024) escalado a V y centrado."""
    src = load(name, "RGBA").resize((V, V), Image.LANCZOS)
    out = Image.new("RGBA", (P, P), (0, 0, 0, 0))
    out.paste(src, ((P - V) // 2, (P - V) // 2))
    return out


def full_icon(size):
    return load("icon-full").resize((size, size), Image.LANCZOS).convert("RGBA")


def rounded(img, radius_frac):
    s = img.size[0]
    m = rrect_mask(s, (0, 0, s, s), radius_frac * s, 4)
    out = img.convert("RGBA")
    out.putalpha(m)
    return out


def save(img, path, mode):
    path.parent.mkdir(parents=True, exist_ok=True)
    img.convert(mode).save(path, optimize=True)


def android():
    dens = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
    for name, k in dens.items():
        d = RES / f"mipmap-{name}"
        P = round(108 * k)
        V = round(72 * k)
        # Fondo: lila liso (el teléfono no necesita más: la malla va dentro de su pantalla).
        save(Image.new("RGB", (P, P), LILA), d / "ic_launcher_background.png", "RGB")
        save(layer("icon-fg", P, V), d / "ic_launcher_foreground.png", "RGBA")
        save(layer("icon-mono", P, V), d / "ic_launcher_monochrome.png", "RGBA")
        # Heredado (< API 26): cuadrado redondeado, 48 dp.
        L = round(48 * k)
        save(rounded(full_icon(L * 4).resize((L, L), Image.LANCZOS), 0.2), d / "ic_launcher.png", "RGBA")
    xml = RES / "mipmap-anydpi-v26/ic_launcher.xml"
    xml.parent.mkdir(parents=True, exist_ok=True)
    xml.write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@mipmap/ic_launcher_background" />\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />\n'
        "</adaptive-icon>\n",
        encoding="utf-8",
    )


def ios():
    master = full_icon(2048)
    contents = json.loads((ICONSET / "Contents.json").read_text())
    for im in contents["images"]:
        px = round(float(im["size"].split("x")[0]) * int(im["scale"][:-1]))
        save(master.resize((px, px), Image.LANCZOS), ICONSET / im["filename"], "RGB")


def play():
    icon = full_icon(2048).resize((512, 512), Image.LANCZOS)
    fg = feature_graphic()
    for lang in ("es-ES", "en-US"):
        d = FASTLANE / lang / "images"
        save(icon, d / "icon.png", "RGBA")
        save(fg, d / "featureGraphic.png", "RGB")


def feature_graphic():
    ss = 2
    W, H = 1024 * ss, 500 * ss
    img = Image.new("RGB", (W, H), CREMA)
    # Tres columnas de tarjetas, desfasadas y cortadas arriba y abajo: la galería sin fin.
    cw, ch, gap = 138 * ss, 245 * ss, 14 * ss
    x0 = 470 * ss
    offsets = [-86, -22, -132, -54]
    for c, col in enumerate(CARD_COLUMNS):
        x = x0 + c * (cw + gap)
        y = offsets[c] * ss
        for n in col:
            card = load(f"card-{n:02d}").resize((cw, ch), Image.LANCZOS)
            mask = Image.new("L", (cw * 4, ch * 4), 0)
            ImageDraw.Draw(mask).rounded_rectangle((0, 0, cw * 4 - 1, ch * 4 - 1), radius=24 * ss * 4, fill=255)
            mask = mask.resize((cw, ch), Image.LANCZOS)
            img.paste(card, (x, y), mask)
            # Filo neutro de 1 px (como en la galería de la app).
            ring = Image.new("L", (cw * 4, ch * 4), 0)
            dr = ImageDraw.Draw(ring)
            dr.rounded_rectangle((0, 0, cw * 4 - 1, ch * 4 - 1), radius=24 * ss * 4, fill=255)
            dr.rounded_rectangle((ss * 4, ss * 4, cw * 4 - 1 - ss * 4, ch * 4 - 1 - ss * 4), radius=(24 * ss - ss) * 4, fill=0)
            img.paste(Image.new("RGB", (cw, ch), HAIRLINE), (x, y), ring.resize((cw, ch), Image.LANCZOS))
            y += ch + gap
    # Marca: icono + nombre en Bricolage Grotesque.
    isz = 108 * ss
    ix, iy = 64 * ss, 134 * ss
    ic = rounded(full_icon(isz * 2).resize((isz, isz), Image.LANCZOS), 0.225)
    img.paste(ic.convert("RGB"), (ix, iy), ic.getchannel("A"))
    font = ImageFont.truetype(str(FONT), 86 * ss)
    # Bricolage tiene tres ejes (opsz, wght, wdth) y el primero no es el peso:
    # se elige cada uno por nombre. El tamaño óptico sigue al tamaño en puntos.
    wanted = {b"Optical size": 86, b"Weight": 600}
    font.set_variation_by_axes(
        [
            min(max(wanted.get(a["name"], a["default"]), a["minimum"]), a["maximum"])
            for a in font.get_variation_axes()
        ]
    )
    d = ImageDraw.Draw(img)
    d.text((ix - 3 * ss, iy + isz + 26 * ss), "Pastelia", font=font, fill=INK)
    return img.resize((1024, 500), Image.LANCZOS)


if __name__ == "__main__":
    both = "--render" in sys.argv
    if both or "--render-icon" in sys.argv or not (RENDERS / "icon-full.png").exists():
        render_icon()
    if both or "--render-cards" in sys.argv or not (RENDERS / "card-01.png").exists():
        render_cards()
    android()
    ios()
    play()
    print("listo")
