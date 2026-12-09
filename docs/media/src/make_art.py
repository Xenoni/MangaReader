"""Generates the README banners (light and dark) and the social preview.

All shapes are drawn here; the only bitmap is the app icon (Resources/AppIcon.png). To rebuild
from the repository root (needs Python 3, ImageMagick, Inkscape and the Inter font):

    cd docs/media/src
    magick ../../../Resources/AppIcon.png -resize 256x256 -strip PNG24:icon256.png
    python3 make_art.py
    for n in banner-light banner-dark social-preview; do
        inkscape $n.src.svg --export-text-to-path --export-plain-svg --export-filename=$n.svg
    done
    mv banner-light.svg banner-dark.svg ..
    inkscape social-preview.svg --export-type=png --export-filename=../social-preview.png
    rm icon256.png *.src.svg social-preview.svg

Turning the text into outlines keeps the look the same wherever the SVG is shown (GitHub serves
SVGs as images, without web fonts). Inter is under the SIL Open Font License.
"""
import base64, pathlib

HERE = pathlib.Path(__file__).parent
ICON = base64.b64encode((HERE / "icon256.png").read_bytes()).decode()

THEMES = {
    "light": dict(
        bg1="#FBFBFA", bg2="#E3E3E1", stroke="#D1D9E0",
        title="#1F2328", text="#3D444D", muted="#656D76",
        frame="#2B2B2D", frameEdge="#1B1B1C", screen="#FFFFFF",
        p1="#EDEDEB", p2="#D9D9D6", p3="#C4C4C0", ink="#3A3A3C", bubble="#FFFFFF", bubbleInk="#3A3A3C",
        shadow="0.18",
    ),
    "dark": dict(
        bg1="#2C2C2E", bg2="#161618", stroke="#3D444D",
        title="#F0F6FC", text="#D1D7E0", muted="#9198A1",
        frame="#0E0E0F", frameEdge="#6E6E73", screen="#1C1C1E",
        p1="#2C2C2E", p2="#3A3A3C", p3="#4A4A4D", ink="#D1D1D6", bubble="#EDEDED", bubbleInk="#3A3A3C",
        shadow="0.55",
    ),
}

FONT = "font-family=\"Inter\""


def icon(x, y, size, t):
    r = size * 0.2237
    return f"""
  <defs>
    <clipPath id="iconMask"><rect x="{x}" y="{y}" width="{size}" height="{size}" rx="{r:.1f}"/></clipPath>
    <filter id="iconShadow" x="-20%" y="-20%" width="140%" height="150%">
      <feDropShadow dx="0" dy="{size*0.04:.1f}" stdDeviation="{size*0.05:.1f}" flood-color="#000" flood-opacity="{t['shadow']}"/>
    </filter>
  </defs>
  <rect x="{x}" y="{y}" width="{size}" height="{size}" rx="{r:.1f}" fill="{t['bg2']}" filter="url(#iconShadow)"/>
  <image x="{x}" y="{y}" width="{size}" height="{size}" clip-path="url(#iconMask)" href="data:image/png;base64,{ICON}"/>
  <rect x="{x+0.5}" y="{y+0.5}" width="{size-1}" height="{size-1}" rx="{r:.1f}" fill="none" stroke="#000" stroke-opacity="0.08"/>"""


def phone(x, y, w, t):
    """An iPhone-like outline showing an abstract manga page: panels, a speech bubble, motion lines."""
    h = w * 2.05
    r = w * 0.17
    b = w * 0.045  # bezel
    sx, sy, sw, sh = x + b, y + b, w - 2 * b, h - 2 * b
    sr = r - b
    g = sw * 0.035  # gutter between panels
    m = sw * 0.06   # page margin
    px, py, pw = sx + m, sy + sh * 0.075, sw - 2 * m
    ph = sh * 0.86
    rows = [0.27, 0.33, 0.40]
    panels = []
    cy = py
    # row 1: one wide panel
    h1 = ph * rows[0] - g
    panels.append((px, cy, pw, h1, t["p1"]))
    cy += h1 + g
    # row 2: two panels, 60/40
    h2 = ph * rows[1] - g
    w2 = pw * 0.6 - g / 2
    panels.append((px, cy, w2, h2, t["p2"]))
    panels.append((px + w2 + g, cy, pw - w2 - g, h2, t["p1"]))
    row2y = cy
    cy += h2 + g
    # row 3: tall panel + two stacked
    h3 = ph * rows[2] - g
    w3 = pw * 0.45 - g / 2
    panels.append((px, cy, w3, h3, t["p1"]))
    hs = (h3 - g) / 2
    panels.append((px + w3 + g, cy, pw - w3 - g, hs, t["p3"]))
    panels.append((px + w3 + g, cy + hs + g, pw - w3 - g, hs, t["p2"]))
    row3y = cy
    out = [f"""
  <defs>
    <filter id="phoneShadow" x="-30%" y="-10%" width="160%" height="125%">
      <feDropShadow dx="0" dy="{w*0.05:.1f}" stdDeviation="{w*0.07:.1f}" flood-color="#000" flood-opacity="{t['shadow']}"/>
    </filter>
    <clipPath id="screen"><rect x="{sx:.1f}" y="{sy:.1f}" width="{sw:.1f}" height="{sh:.1f}" rx="{sr:.1f}"/></clipPath>
  </defs>
  <rect x="{x}" y="{y}" width="{w}" height="{h:.1f}" rx="{r:.1f}" fill="{t['frame']}" stroke="{t['frameEdge']}" stroke-width="1.5" filter="url(#phoneShadow)"/>
  <g clip-path="url(#screen)">
    <rect x="{sx:.1f}" y="{sy:.1f}" width="{sw:.1f}" height="{sh:.1f}" fill="{t['screen']}"/>"""]
    for (a, b_, c, d, f) in panels:
        out.append(f'    <rect x="{a:.1f}" y="{b_:.1f}" width="{c:.1f}" height="{d:.1f}" fill="{f}" stroke="{t["ink"]}" stroke-width="{w*0.012:.2f}"/>')
    # motion lines in the first panel
    x0, y0, ww, hh = panels[0][:4]
    for i in range(6):
        yy = y0 + hh * (0.22 + i * 0.11)
        out.append(f'    <line x1="{x0 + ww*0.08:.1f}" y1="{yy:.1f}" x2="{x0 + ww*(0.42 + (i % 3)*0.12):.1f}" y2="{yy:.1f}" stroke="{t["ink"]}" stroke-opacity="0.45" stroke-width="{w*0.01:.2f}" stroke-linecap="round"/>')
    # speech bubble across rows 2
    bx, by = panels[2][0] + panels[2][2] * 0.5, row2y + h2 * 0.38
    rx, ry = panels[2][2] * 0.40, h2 * 0.22
    out.append(f'    <path d="M{bx - rx*0.15:.1f} {by + ry*0.85:.1f} L{bx - rx*0.55:.1f} {by + ry*1.75:.1f} L{bx + rx*0.15:.1f} {by + ry*0.9:.1f} Z" fill="{t["bubble"]}" stroke="{t["ink"]}" stroke-width="{w*0.012:.2f}" stroke-linejoin="round"/>')
    out.append(f'    <ellipse cx="{bx:.1f}" cy="{by:.1f}" rx="{rx:.1f}" ry="{ry:.1f}" fill="{t["bubble"]}" stroke="{t["ink"]}" stroke-width="{w*0.012:.2f}"/>')
    out.append(f'    <rect x="{bx - rx*0.55:.1f}" y="{by - ry*0.08:.1f}" width="{rx*1.1:.1f}" height="{ry*0.16:.1f}" rx="{ry*0.08:.1f}" fill="{t["bubble"]}"/>')
    for k, frac in enumerate((0.75, 0.5)):
        out.append(f'    <rect x="{bx - rx*frac*0.8:.1f}" y="{by - ry*0.3 + k*ry*0.45:.1f}" width="{rx*frac*1.6:.1f}" height="{ry*0.14:.1f}" rx="{ry*0.07:.1f}" fill="{t["bubbleInk"]}" fill-opacity="0.55"/>')
    # a small horizon in the tall panel
    tx, ty, tw, th = panels[3][:4]
    out.append(f'    <path d="M{tx:.1f} {ty + th*0.68:.1f} Q{tx + tw*0.5:.1f} {ty + th*0.58:.1f} {tx + tw:.1f} {ty + th*0.66:.1f}" fill="none" stroke="{t["ink"]}" stroke-opacity="0.6" stroke-width="{w*0.01:.2f}"/>')
    out.append(f'    <circle cx="{tx + tw*0.62:.1f}" cy="{ty + th*0.32:.1f}" r="{tw*0.14:.1f}" fill="none" stroke="{t["ink"]}" stroke-opacity="0.6" stroke-width="{w*0.01:.2f}"/>')
    # Dynamic Island and home indicator
    out.append(f'    <rect x="{sx + sw*0.34:.1f}" y="{sy + sh*0.018:.1f}" width="{sw*0.32:.1f}" height="{sh*0.034:.1f}" rx="{sh*0.017:.1f}" fill="#000"/>')
    out.append(f'    <rect x="{sx + sw*0.33:.1f}" y="{sy + sh*0.965:.1f}" width="{sw*0.34:.1f}" height="{sh*0.009:.1f}" rx="{sh*0.0045:.1f}" fill="{t["ink"]}" fill-opacity="0.7"/>')
    out.append("  </g>")
    return "\n".join(out)


def background(W, H, t):
    return f"""
  <defs>
    <radialGradient id="bg" cx="0.22" cy="0.2" r="1.05">
      <stop offset="0" stop-color="{t['bg1']}"/>
      <stop offset="1" stop-color="{t['bg2']}"/>
    </radialGradient>
  </defs>
  <rect x="0.5" y="0.5" width="{W-1}" height="{H-1}" rx="20" fill="url(#bg)" stroke="{t['stroke']}"/>"""


def banner(name):
    t = THEMES[name]
    W, H = 1280, 400
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" role="img" aria-labelledby="title desc">
  <title id="title">MangaReader</title>
  <desc id="desc">A native manga reader for iPhone and iPad, with offline reading and importable sources. It builds from Linux with xtool.</desc>{background(W, H, t)}{icon(84, 112, 176, t)}
  <text x="300" y="184" {FONT} font-size="72" font-weight="700" letter-spacing="-1.4" fill="{t['title']}">MangaReader</text>
  <text x="303" y="238" {FONT} font-size="32" font-weight="500" fill="{t['text']}">Native manga reader for iPhone and iPad</text>
  <text x="303" y="286" {FONT} font-size="25" font-weight="400" fill="{t['muted']}">Offline reading · Importable sources · Builds on Linux</text>
{phone(1018, 44, 152, t)}
</svg>
"""


def social():
    t = THEMES["dark"]
    W, H = 1280, 640
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">
  <defs>
    <radialGradient id="bg" cx="0.25" cy="0.2" r="1.1">
      <stop offset="0" stop-color="{t['bg1']}"/>
      <stop offset="1" stop-color="{t['bg2']}"/>
    </radialGradient>
  </defs>
  <rect width="{W}" height="{H}" fill="url(#bg)"/>{icon(96, 150, 208, t)}
  <text x="96" y="452" {FONT} font-size="76" font-weight="700" letter-spacing="-1.5" fill="{t['title']}">MangaReader</text>
  <text x="98" y="508" {FONT} font-size="32" font-weight="500" fill="{t['text']}">Native manga reader for iPhone and iPad</text>
  <text x="98" y="556" {FONT} font-size="25" font-weight="400" fill="{t['muted']}">Offline reading · Importable sources · Builds on Linux · MIT</text>
{phone(902, 66, 248, t)}
</svg>
"""


(HERE / "banner-light.src.svg").write_text(banner("light"))
(HERE / "banner-dark.src.svg").write_text(banner("dark"))
(HERE / "social-preview.src.svg").write_text(social())
print("ok")
