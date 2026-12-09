"""Generates the demo source in docs/demo: four made-up series with original covers and one six-page
chapter, all drawn here from simple shapes. It exists so screenshots can show real app screens without
commercial manga. Everything it produces is part of this repository and covered by its MIT license.

Run from the repository root (needs Python 3, Inkscape, ImageMagick and the Inter font):

    python3 docs/media/src/make_demo.py

The app reads the files from GitHub over https, so they only work once they are on the main branch.
"""
import json, pathlib, subprocess, tempfile, random

ROOT = pathlib.Path(__file__).resolve().parents[3]
OUT = ROOT / "docs" / "demo"
BASE = "https://raw.githubusercontent.com/Xenoni/MangaReader/main/docs/demo"

INK, PAPER, MID, LIGHT = "#1d1d1f", "#fbfbf9", "#8e8e93", "#d8d8d4"
FONT = 'font-family="Inter"'

SERIES = [
    dict(id="night-platform", title="Night Platform", status="ongoing", motif="station",
         summary="A night-shift guard at a small train station keeps a log of the passengers who arrive after "
                 "the last train has left. Demo content made for MangaReader.",
         chapters=["The Last Timetable", "Lanterns", "Ticket Without a Date", "Crossing", "Fog Signal",
                   "Platform Two", "The Night Inspector", "Lost Property", "Coal and Tea", "Switchman",
                   "First Light", "Departure"]),
    dict(id="graphite", title="Graphite", status="completed", motif="pencil",
         summary="An art student finds that every line she erases shows up somewhere else in the city. "
                 "Demo content made for MangaReader.",
         chapters=["Sketchbook", "Eraser Marks", "Shading", "Final Line"]),
    dict(id="salt-and-static", title="Salt and Static", status="ongoing", motif="waves",
         summary="Two radio operators on a lighthouse island try to answer a signal nobody else can hear. "
                 "Demo content made for MangaReader.",
         chapters=["Low Tide", "Frequency", "Storm Watch"]),
    dict(id="the-quiet-archive", title="The Quiet Archive", status="ongoing", motif="shelves",
         summary="A librarian catalogues books that haven't been written yet. Demo content made for MangaReader.",
         chapters=["Accession Number", "Overdue"]),
]


def svg(w, h, body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">{body}</svg>'


def render(svg_text, target, gray=True):
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        src = pathlib.Path(tmp) / "in.svg"
        png = pathlib.Path(tmp) / "out.png"
        src.write_text(svg_text)
        subprocess.run(["inkscape", str(src), "--export-type=png", f"--export-filename={png}"],
                       check=True, capture_output=True)
        args = ["magick", str(png), "-background", PAPER, "-alpha", "remove", "-strip"]
        if gray:
            args += ["-colorspace", "Gray", "-colors", "32"]
        args += ["-define", "png:compression-level=9", str(target)]
        subprocess.run(args, check=True)


# ---------- motifs (used on covers and pages) ----------

def motif(kind, x, y, w, h, rnd):
    out = []
    if kind == "station":
        out.append(f'<circle cx="{x+w*0.72}" cy="{y+h*0.28}" r="{w*0.11}" fill="{PAPER}" stroke="{INK}" stroke-width="4"/>')
        out.append(f'<rect x="{x}" y="{y+h*0.62}" width="{w}" height="{h*0.06}" fill="{INK}"/>')
        for i in range(7):
            px = x + w * (0.08 + i * 0.14)
            out.append(f'<rect x="{px}" y="{y+h*0.36}" width="{w*0.025}" height="{h*0.26}" fill="{INK}"/>')
        out.append(f'<rect x="{x+w*0.05}" y="{y+h*0.34}" width="{w*0.9}" height="{h*0.03}" fill="{INK}"/>')
        for i in range(9):
            ly = y + h * (0.72 + i * 0.03)
            out.append(f'<line x1="{x + w*0.5 - i*w*0.06}" y1="{ly}" x2="{x + w*0.5 + i*w*0.06}" y2="{ly}" stroke="{INK}" stroke-width="3"/>')
        out.append(f'<line x1="{x+w*0.5}" y1="{y+h*0.7}" x2="{x}" y2="{y+h}" stroke="{INK}" stroke-width="5"/>')
        out.append(f'<line x1="{x+w*0.5}" y1="{y+h*0.7}" x2="{x+w}" y2="{y+h}" stroke="{INK}" stroke-width="5"/>')
    elif kind == "pencil":
        cx, cy = x + w * 0.5, y + h * 0.5
        out.append(f'<g transform="rotate(-35 {cx} {cy})">'
                   f'<rect x="{cx - w*0.07}" y="{cy - h*0.38}" width="{w*0.14}" height="{h*0.58}" fill="{PAPER}" stroke="{INK}" stroke-width="6"/>'
                   f'<rect x="{cx - w*0.07}" y="{cy - h*0.38}" width="{w*0.14}" height="{h*0.07}" fill="{MID}" stroke="{INK}" stroke-width="6"/>'
                   f'<path d="M{cx - w*0.07} {cy + h*0.2} L{cx} {cy + h*0.36} L{cx + w*0.07} {cy + h*0.2} Z" fill="{LIGHT}" stroke="{INK}" stroke-width="6"/>'
                   f'<path d="M{cx - w*0.025} {cy + h*0.3} L{cx} {cy + h*0.36} L{cx + w*0.025} {cy + h*0.3} Z" fill="{INK}"/></g>')
        for i in range(5):
            yy = y + h * (0.12 + i * 0.18)
            out.append(f'<path d="M{x + w*0.05} {yy} q{w*0.15} {-h*0.05} {w*0.3} 0 t{w*0.3} 0" fill="none" stroke="{INK}" stroke-opacity="0.35" stroke-width="4"/>')
    elif kind == "waves":
        out.append(f'<rect x="{x+w*0.62}" y="{y+h*0.18}" width="{w*0.1}" height="{h*0.42}" fill="{PAPER}" stroke="{INK}" stroke-width="5"/>')
        out.append(f'<path d="M{x+w*0.6} {y+h*0.18} L{x+w*0.67} {y+h*0.08} L{x+w*0.74} {y+h*0.18} Z" fill="{INK}"/>')
        for i in range(3):
            r = w * (0.12 + i * 0.1)
            out.append(f'<path d="M{x+w*0.67 - r} {y+h*0.12} A{r} {r} 0 0 1 {x+w*0.67 + r} {y+h*0.12}" fill="none" stroke="{INK}" stroke-opacity="{0.7 - i*0.2}" stroke-width="4"/>')
        for i in range(6):
            yy = y + h * (0.62 + i * 0.065)
            out.append(f'<path d="M{x} {yy} q{w*0.0625} {-h*0.03} {w*0.125} 0 t{w*0.125} 0 t{w*0.125} 0 t{w*0.125} 0 t{w*0.125} 0 t{w*0.125} 0 t{w*0.125} 0 t{w*0.125} 0" fill="none" stroke="{INK}" stroke-width="4"/>')
    elif kind == "shelves":
        for row in range(4):
            sy = y + h * (0.08 + row * 0.23)
            out.append(f'<rect x="{x + w*0.04}" y="{sy + h*0.18}" width="{w*0.92}" height="{h*0.02}" fill="{INK}"/>')
            bx = x + w * 0.06
            while bx < x + w * 0.9:
                bw = w * rnd.uniform(0.035, 0.07)
                bh = h * rnd.uniform(0.11, 0.17)
                fill = rnd.choice([PAPER, LIGHT, MID])
                out.append(f'<rect x="{bx}" y="{sy + h*0.18 - bh}" width="{bw}" height="{bh}" fill="{fill}" stroke="{INK}" stroke-width="3"/>')
                bx += bw + w * 0.006
    return "".join(out)


# ---------- covers ----------

def cover(series):
    w, h = 600, 900
    rnd = random.Random(series["id"])
    words = series["title"].split()
    lines = [" ".join(words[:2]), " ".join(words[2:])] if len(words) > 2 else [series["title"]]
    title = "".join(
        f'<text x="48" y="{150 + i*74}" {FONT} font-size="68" font-weight="800" letter-spacing="-1.5" fill="{INK}">{t}</text>'
        for i, t in enumerate(lines))
    body = (f'<rect width="{w}" height="{h}" fill="{PAPER}"/>'
            f'<rect x="18" y="18" width="{w-36}" height="{h-36}" fill="none" stroke="{INK}" stroke-width="6"/>'
            f'{title}'
            f'<g>{motif(series["motif"], 48, 300, w - 96, 500, rnd)}</g>'
            f'<rect x="48" y="{h-96}" width="110" height="40" fill="{INK}"/>'
            f'<text x="103" y="{h-68}" {FONT} font-size="22" font-weight="700" fill="{PAPER}" text-anchor="middle" letter-spacing="3">DEMO</text>'
            f'<text x="{w-48}" y="{h-68}" {FONT} font-size="20" fill="{INK}" text-anchor="end">MangaReader</text>')
    return svg(w, h, body)


# ---------- chapter pages ----------

def bubble(cx, cy, text_lines, size=30, tail=(0, 1)):
    width = max(len(t) for t in text_lines) * size * 0.56 + 60
    height = len(text_lines) * size * 1.3 + 40
    tx, ty = tail
    t = "".join(
        f'<text x="{cx}" y="{cy - height/2 + 40 + i*size*1.3 + size*0.35}" {FONT} font-size="{size}" font-weight="500" fill="{INK}" text-anchor="middle">{line}</text>'
        for i, line in enumerate(text_lines))
    return (f'<path d="M{cx - 20} {cy + height*0.35} L{cx + tx*90} {cy + height/2 + ty*60} L{cx + 25} {cy + height*0.4} Z" fill="{PAPER}" stroke="{INK}" stroke-width="4" stroke-linejoin="round"/>'
            f'<ellipse cx="{cx}" cy="{cy}" rx="{width/2}" ry="{height/2}" fill="{PAPER}" stroke="{INK}" stroke-width="4"/>'
            f'<rect x="{cx - 30}" y="{cy + height*0.3}" width="60" height="12" fill="{PAPER}"/>{t}')


_clips = iter(range(10_000))


def panel(x, y, w, h, inner=""):
    """A panel: its drawing is clipped to the frame, then the frame is drawn on top."""
    cid = f"p{next(_clips)}"
    return (f'<clipPath id="{cid}"><rect width="{w}" height="{h}"/></clipPath>'
            f'<g transform="translate({x} {y})"><g clip-path="url(#{cid})">'
            f'<rect width="{w}" height="{h}" fill="{PAPER}"/>{inner}</g>'
            f'<rect width="{w}" height="{h}" fill="none" stroke="{INK}" stroke-width="7"/></g>')


def rain(w, h, rnd, n=60):
    return "".join(
        f'<line x1="{(sx := rnd.uniform(0, w))}" y1="{(sy := rnd.uniform(0, h))}" x2="{sx - 18}" y2="{sy + 60}" stroke="{INK}" stroke-opacity="0.45" stroke-width="3"/>'
        for _ in range(n))


def speed(w, h, cx, cy, n=48):
    import math
    out = []
    for i in range(n):
        a = 2 * math.pi * i / n
        r1, r2 = min(w, h) * 0.28, max(w, h)
        out.append(f'<line x1="{cx + r1*math.cos(a)}" y1="{cy + r1*math.sin(a)}" x2="{cx + r2*math.cos(a)}" y2="{cy + r2*math.sin(a)}" stroke="{INK}" stroke-opacity="0.6" stroke-width="{2 + (i % 3)}"/>')
    return "".join(out)


def pages():
    W, H, M, G = 900, 1350, 50, 26
    rnd = random.Random(7)
    iw = W - 2 * M
    result = []

    # 1: title page
    result.append(
        f'<rect width="{W}" height="{H}" fill="{PAPER}"/>'
        + panel(M, M, iw, 760, motif("station", 40, 40, iw - 80, 680, rnd))
        + f'<text x="{W/2}" y="940" {FONT} font-size="84" font-weight="800" letter-spacing="-2" fill="{INK}" text-anchor="middle">Night Platform</text>'
        + f'<text x="{W/2}" y="1010" {FONT} font-size="36" fill="{INK}" text-anchor="middle">Chapter 1 · The Last Timetable</text>'
        + f'<text x="{W/2}" y="1210" {FONT} font-size="24" fill="{MID}" text-anchor="middle">Demo chapter for MangaReader. Original art, MIT licensed.</text>')

    # 2: arrival in the rain
    h1, h2 = 520, H - 2 * M - 520 - G
    result.append(
        f'<rect width="{W}" height="{H}" fill="{PAPER}"/>'
        + panel(M, M, iw, h1, f'<rect width="{iw}" height="{h1}" fill="{LIGHT}"/>'
                + motif("station", 0, 40, iw, h1, rnd) + rain(iw, h1, rnd))
        + panel(M, M + h1 + G, iw * 0.55, h2, rain(iw * 0.55, h2, rnd, 40)
                + bubble(iw * 0.275, h2 * 0.35, ["Is this the", "right station?"]))
        + panel(M + iw * 0.55 + G, M + h1 + G, iw * 0.45 - G, h2,
                f'<rect x="{(iw*0.45-G)*0.2}" y="{h2*0.55}" width="{(iw*0.45-G)*0.6}" height="{h2*0.3}" fill="{PAPER}" stroke="{INK}" stroke-width="5"/>'
                + f'<line x1="{(iw*0.45-G)*0.25}" y1="{h2*0.63}" x2="{(iw*0.45-G)*0.75}" y2="{h2*0.63}" stroke="{INK}" stroke-width="3"/>'
                + f'<line x1="{(iw*0.45-G)*0.25}" y1="{h2*0.71}" x2="{(iw*0.45-G)*0.65}" y2="{h2*0.71}" stroke="{INK}" stroke-width="3"/>'
                + bubble((iw * 0.45 - G) / 2, h2 * 0.25, ["It's the only", "one left."], size=26)))

    # 3: the timetable
    third = (H - 2 * M - 2 * G) / 3
    rows = "".join(
        f'<text x="60" y="{120 + i*52}" {FONT} font-size="30" font-weight="600" fill="{INK}">{t}</text>'
        f'<text x="{iw - 60}" y="{120 + i*52}" {FONT} font-size="30" fill="{INK}" text-anchor="end">{d}</text>'
        for i, (t, d) in enumerate([("22:10", "Harbour"), ("22:45", "North Gate"), ("23:20", "Hollow Bay")]))
    result.append(
        f'<rect width="{W}" height="{H}" fill="{PAPER}"/>'
        + panel(M, M, iw, third, f'<rect x="30" y="30" width="{iw-60}" height="{third-60}" fill="{PAPER}" stroke="{INK}" stroke-width="4"/>' + rows
                + f'<line x1="40" y1="{third*0.62}" x2="{iw-40}" y2="{third*0.42}" stroke="{INK}" stroke-width="6"/>')
        + panel(M, M + third + G, iw, third, bubble(iw / 2, third / 2, ["The last train left", "an hour ago."], size=34))
        + panel(M, M + 2 * (third + G), iw, third, speed(iw, third, iw / 2, third / 2)
                + f'<text x="{iw/2}" y="{third/2 + 22}" {FONT} font-size="64" font-weight="800" fill="{INK}" text-anchor="middle">...then we walk.</text>'))

    # 4: the walk along the tracks
    result.append(
        f'<rect width="{W}" height="{H}" fill="{PAPER}"/>'
        + panel(M, M, iw, H - 2 * M,
                f'<circle cx="{iw*0.7}" cy="260" r="110" fill="{PAPER}" stroke="{INK}" stroke-width="5"/>'
                + "".join(f'<line x1="{iw/2 - i*48}" y1="{560 + i*62}" x2="{iw/2 + i*48}" y2="{560 + i*62}" stroke="{INK}" stroke-width="{3 + i*0.6}"/>' for i in range(12))
                + f'<line x1="{iw/2}" y1="540" x2="0" y2="{H - 2*M}" stroke="{INK}" stroke-width="7"/>'
                + f'<line x1="{iw/2}" y1="540" x2="{iw}" y2="{H - 2*M}" stroke="{INK}" stroke-width="7"/>'
                + f'<rect x="0" y="520" width="{iw}" height="18" fill="{INK}"/>'
                + bubble(iw * 0.3, 260, ["Hollow Bay is", "four miles", "down the line."], size=30, tail=(1, 1))))

    # 5: lantern
    hh = (H - 2 * M - G) / 2
    result.append(
        f'<rect width="{W}" height="{H}" fill="{PAPER}"/>'
        + panel(M, M, iw * 0.4, hh, f'<rect width="{iw*0.4}" height="{hh}" fill="{INK}"/>'
                + f'<circle cx="{iw*0.2}" cy="{hh*0.45}" r="70" fill="{PAPER}"/>'
                + f'<rect x="{iw*0.2 - 40}" y="{hh*0.45 - 90}" width="80" height="180" fill="none" stroke="{MID}" stroke-width="6"/>')
        + panel(M + iw * 0.4 + G, M, iw * 0.6 - G, hh, bubble((iw * 0.6 - G) / 2, hh / 2, ["Someone left", "a lantern on", "the bench."], size=32))
        + panel(M, M + hh + G, iw, hh, motif("station", 0, 30, iw, hh, rnd)
                + f'<circle cx="{iw*0.2}" cy="{hh*0.55}" r="26" fill="{INK}"/>'
                + "".join(f'<line x1="{iw*0.2}" y1="{hh*0.55}" x2="{iw*0.2 + 80*__import__("math").cos(a/4)}" y2="{hh*0.55 + 80*__import__("math").sin(a/4)}" stroke="{INK}" stroke-width="3"/>' for a in range(0, 25))))

    # 6: end
    result.append(
        f'<rect width="{W}" height="{H}" fill="{PAPER}"/>'
        + panel(M, M, iw, 700, f'<rect width="{iw}" height="700" fill="{LIGHT}"/>' + motif("waves", 40, 60, iw - 80, 600, rnd))
        + f'<text x="{W/2}" y="920" {FONT} font-size="54" font-weight="800" fill="{INK}" text-anchor="middle">End of the demo chapter</text>'
        + f'<text x="{W/2}" y="990" {FONT} font-size="28" fill="{INK}" text-anchor="middle">Use the buttons at the bottom for the next chapter,</text>'
        + f'<text x="{W/2}" y="1032" {FONT} font-size="28" fill="{INK}" text-anchor="middle">or switch reading modes from the top bar.</text>'
        + f'<text x="{W/2}" y="1210" {FONT} font-size="24" fill="{MID}" text-anchor="middle">Every chapter in the demo source uses these six pages.</text>')
    return [svg(W, H, p) for p in result]


def main():
    for s in SERIES:
        render(cover(s), OUT / "covers" / f"{s['id']}.png")
    for i, p in enumerate(pages(), start=1):
        render(p, OUT / "pages" / f"{i}.png")

    popular = {"manga": [
        {"id": s["id"], "title": s["title"], "summary": s["summary"], "status": s["status"],
         "cover": f"{BASE}/covers/{s['id']}.png"} for s in SERIES]}
    (OUT / "popular.json").write_text(json.dumps(popular, indent=2, ensure_ascii=False) + "\n")

    (OUT / "chapters").mkdir(exist_ok=True)
    for s in SERIES:
        chapters = {"chapters": [
            {"id": f"c{n}", "number": n, "title": t, "date": f"2026-{1 + (n - 1) % 12:02d}-15T12:00:00Z"}
            for n, t in enumerate(s["chapters"], start=1)]}
        (OUT / "chapters" / f"{s['id']}.json").write_text(json.dumps(chapters, indent=2) + "\n")

    (OUT / "pages.json").write_text(json.dumps(
        {"pages": [f"{BASE}/pages/{i}.png" for i in range(1, 7)]}, indent=2) + "\n")

    source = {
        "id": "mangareader-demo",
        "name": "MangaReader demo",
        "version": 1,
        "type": "json",
        "baseURL": BASE,
        "popular": {"url": "/popular.json", "list": "manga", "id": "id", "title": "title",
                    "cover": "cover", "summary": "summary", "status": "status"},
        "chapters": {"url": "/chapters/{id}.json", "list": "chapters", "id": "id", "number": "number",
                     "title": "title", "date": "date", "order": "asc"},
        "pages": {"url": "/pages.json", "list": "pages", "page": "."},
    }
    (OUT / "source.json").write_text(json.dumps(source, indent=2) + "\n")
    print("demo written to", OUT)


if __name__ == "__main__":
    main()
