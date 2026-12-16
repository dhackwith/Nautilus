"""Draws Nautilus's shell (Textures/*.tga) and writes where its pieces sit (Art.lua).

A nautilus shell is one chamber over and over, each turned a little and a little smaller than the last. So the addon
needs one chamber, one open mouth and the plain shell the colours grow over; it tints, turns and sizes them itself.
Every piece lies inside the circle that fits its square picture, so turning one never cuts its corners.

    python tools/art.py        (needs Pillow)"""
import math
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "Textures")

TURN = 2.5                          # how much wider a full turn makes the shell
PER_TURN = 21                       # chambers in a turn
B = math.log(TURN) / (2 * math.pi)
STEP = 2 * math.pi / PER_TURN
MOUTH, OPEN = -2.05, 1.5            # where the newest chamber ends and how wide the mouth gapes (y down, radians)


def rad(t):
    return math.exp(B * (t - MOUTH))


def at(t, r):
    return math.cos(t) * r, math.sin(t) * r


def quad(p0, p1, p2, n=24):
    return [tuple((1 - k / n) ** 2 * p0[j] + 2 * (1 - k / n) * (k / n) * p1[j] + (k / n) ** 2 * p2[j] for j in (0, 1)) for k in range(1, n + 1)]


def chamber():
    a, b = MOUTH - STEP, MOUTH
    bow = STEP * 0.75
    out = [at(a + (b - a) * i / 24, rad(a + (b - a) * i / 24)) for i in range(25)]
    bi = b - bow * 0.15
    wall = quad(out[-1], at(b - bow, rad(b) * 0.72), at(bi, rad(bi) / TURN))
    out += wall
    out += [at(bi - STEP * i / 24, rad(bi - STEP * i / 24) / TURN) for i in range(1, 25)]
    out += quad(out[-1], at(a - bow, rad(a) * 0.72), at(a, rad(a)))
    return out, wall


def mouth():
    a, b = MOUTH, MOUTH + OPEN
    out = [at(a + (b - a) * i / 60, rad(a + (b - a) * i / 60)) for i in range(61)]
    out += quad(out[-1], at(b - 0.16, rad(b) * 0.7), at(b - 0.3, rad(b - 0.3) / TURN))
    out += [at(b - 0.3 - (b - 0.3 - a) * i / 60, rad(b - 0.3 - (b - 0.3 - a) * i / 60) / TURN) for i in range(61)]
    out += quad(out[-1], at(a - STEP * 0.75, rad(a) * 0.72), at(a, rad(a)))
    return out


def circle(pts):
    """A small circle round the points."""
    cx, cy = sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)
    step = 0.1
    far = lambda x, y: max(math.hypot(p[0] - x, p[1] - y) for p in pts)
    while step > 1e-5:
        for dx, dy in ((step, 0), (-step, 0), (0, step), (0, -step)):
            if far(cx + dx, cy + dy) < far(cx, cy) - 1e-9:
                cx, cy = cx + dx, cy + dy
                break
        else:
            step /= 2
    return cx, cy, far(cx, cy)


N = 1024


def piece(pts, centre=None):
    cx, cy, r = centre or circle(pts)
    half = r * 1.07                                   # a clear edge round it
    to = lambda p: ((p[0] - cx) / half * N / 2 + N / 2, (p[1] - cy) / half * N / 2 + N / 2)
    back = lambda x, y: ((x - N / 2) / (N / 2) * half + cx, (y - N / 2) / (N / 2) * half + cy)
    mask = Image.new("L", (N, N))
    ImageDraw.Draw(mask).polygon([to(p) for p in pts], fill=255)
    return {"cx": cx, "cy": cy, "half": half, "to": to, "back": back, "mask": mask}


def across(p, f):
    """A grey picture of f(how far out, 0 at the inner wall to 1 at the outer one)."""
    n = 256
    im = Image.new("L", (n, n))
    for y in range(n):
        for x in range(n):
            px, py = p["back"]((x + 0.5) * N / n, (y + 0.5) * N / n)
            d = math.hypot(px, py)
            t = math.atan2(py, px)
            while t > p["end"]:
                t -= 2 * math.pi
            while t < p["end"] - 2 * math.pi:
                t += 2 * math.pi
            o = rad(t)
            q = (d - o / TURN) / (o - o / TURN)
            im.putpixel((x, y), max(0, min(255, round(255 * f(max(0, min(1, q)))))))
    return im.resize((N, N), Image.BICUBIC)


def line(p, pts, width, closed=True):
    im = Image.new("L", (N, N))
    q = [p["to"](a) for a in pts]
    ImageDraw.Draw(im).line(q + (q[:2] if closed else []), fill=255, width=round(width / p["half"] * N / 2), joint="curve")
    return im


def solid(v):
    return Image.new("L", (N, N), v)


def save(rgb, alpha, name, sizes):
    im = Image.merge("RGBA", (*rgb, alpha))
    for tag, n in sizes:
        # colour spread under the clear parts, so the edges don't darken as it is brought down
        a = alpha.resize((n, n), Image.LANCZOS)
        c = [Image.composite(ch, solid(int(ImageStatMean(ch, alpha))), alpha.point(lambda v: 255 if v > 8 else 0)).resize((n, n), Image.LANCZOS) for ch in rgb]
        Image.merge("RGBA", (*c, a)).save(os.path.join(OUT, name + tag + ".tga"), compression="tga_rle")


def ImageStatMean(ch, mask):
    from PIL import ImageStat
    return ImageStat.Stat(ch, mask).mean[0] if mask.getbbox() else 255


def icon():
    """The addon's icon: a shell on deep water."""
    n, R = 1600, 560
    X, Y = 700, 900
    to = lambda p: (X + p[0] * R, Y + p[1] * R)
    im = Image.new("RGB", (n, n))
    d = ImageDraw.Draw(im)
    for y in range(n):
        t = y / n
        d.line((0, y, n, y), fill=tuple(round(a + (b - a) * t) for a, b in zip((38, 108, 122), (10, 34, 48))))
    d.polygon([to(p) for p in mouth()], fill=(236, 212, 176))
    tints = [(190, 94, 64), (126, 118, 150), (190, 94, 64), (66, 136, 142), (222, 150, 112), (190, 94, 64), (126, 118, 150), (236, 190, 92)]
    pts, _ = chamber()
    for k in range(60):
        th, f = -k * STEP, rad(MOUTH - k * STEP)
        q = [to(((x * math.cos(th) - y * math.sin(th)) * f, (x * math.sin(th) + y * math.cos(th)) * f)) for x, y in pts]
        d.polygon(q, fill=tints[k % len(tints)])
        d.line(q + q[:2], fill=(248, 238, 216), width=max(1, round(16 * f ** 0.6)), joint="curve")
    d.line([to(p) for p in mouth() + mouth()[:2]], fill=(248, 238, 216), width=16, joint="curve")
    im.resize((400, 400), Image.LANCZOS).save(os.path.join(ROOT, "docs", "icon.png"))
    im.resize((64, 64), Image.LANCZOS).convert("RGBA").save(os.path.join(OUT, "icon.tga"), compression="tga_rle")


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(os.path.join(ROOT, "docs"), exist_ok=True)
    three = (("_l", 256), ("_m", 64), ("_s", 16))
    pts, wall = chamber()
    c = piece(pts)
    c["end"] = MOUTH + 0.2
    # the colour: pale at the inner wall, deep at the outer one; the addon tints it
    shade = across(c, lambda q: 1.0 - 0.10 * q - 0.34 * max(0, q - 0.55) / 0.45)
    save((shade, shade, shade), c["mask"], "chamber", three)
    # over it: mother-of-pearl toward the middle, and the walls
    edge = ImageChops.multiply(line(c, pts, 0.014), solid(255))
    pearl = ImageChops.multiply(across(c, lambda q: 0.62 * max(0, 1 - q / 0.62) ** 1.2), c["mask"])
    save((solid(250), solid(238), solid(214)), ImageChops.lighter(edge, pearl), "walls", three)

    pts = mouth()
    m = piece(pts)
    m["end"] = MOUTH + OPEN + 0.2
    g = across(m, lambda q: 1 - q)
    col = [Image.composite(solid(a), solid(b), g) for a, b in ((250, 178), (240, 146), (220, 104))]
    e = line(m, pts, 0.02)
    col = [Image.composite(solid(v), ch, e) for v, ch in zip((244, 232, 208), col)]
    save(col, ImageChops.lighter(m["mask"], e), "mouth", three)

    # the plain shell, before any colour: a turn of the spiral, its chambers drawn faintly
    pts = [at(MOUTH - i * 2 * math.pi / 240, rad(MOUTH - i * 2 * math.pi / 240)) for i in range(241)]
    s = piece(pts, (0, 0, 1.0))
    g = Image.new("L", (N, N))
    for k in range(1, 40):
        th, f = -k * STEP, rad(MOUTH - k * STEP)
        turned = [((x * math.cos(th) - y * math.sin(th)) * f, (x * math.sin(th) + y * math.cos(th)) * f) for x, y in wall]
        w = max(1, round(0.012 * f / s["half"] * N / 2))
        ImageDraw.Draw(g).line([s["to"](p) for p in turned], fill=150, width=w, joint="curve")
    spiral = [at(MOUTH - i * 0.05, rad(MOUTH - i * 0.05)) for i in range(600)]
    ImageDraw.Draw(g).line([s["to"](p) for p in spiral[126:]], fill=170, width=8, joint="curve")
    col = [Image.composite(solid(a), solid(b), g) for a, b in ((176, 224), (150, 206), (116, 172))]
    e = line(s, pts[:-1], 0.018, closed=False)
    col = [Image.composite(solid(v), ch, e) for v, ch in zip((244, 232, 208), col)]
    save(col, ImageChops.lighter(s["mask"], e), "plain", (("_l", 512), ("_m", 128), ("_s", 32)))

    # a dash of thread, for the lure
    n = 256
    d = Image.new("L", (n, n))
    ImageDraw.Draw(d).rounded_rectangle((14, n / 2 - 30, n - 14, n / 2 + 30), 30, fill=255)
    w = Image.new("L", (32, 32), 255)
    Image.merge("RGBA", (w, w, w, d.resize((32, 32), Image.LANCZOS))).save(os.path.join(OUT, "thread.tga"), compression="tga_rle")

    icon()

    with open(os.path.join(ROOT, "Art.lua"), "w", newline="\n") as f:
        f.write("-- Where the shell's pieces sit, in shells one wide from the middle to the newest wall. Written by tools/art.py.\n"
                "local _, N = ...\n"
                "N.Art = {\n  step = %.8f, grow = %.8f, turn = %g, mouth = %.8f,\n" % (STEP, B, TURN, -MOUTH))
        f.write("  chamber = { x = %.6f, y = %.6f, size = %.6f },\n" % (c["cx"], -c["cy"], c["half"] * 2))
        f.write("  open = { x = %.6f, y = %.6f, size = %.6f },\n" % (m["cx"], -m["cy"], m["half"] * 2))
        f.write("  plain = { size = %.6f },\n}\n" % (s["half"] * 2))


main()
