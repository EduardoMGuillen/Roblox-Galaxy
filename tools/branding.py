#!/usr/bin/env python3
"""Genera el icono y el banner (thumbnail) de PLANET COLLECTOR, 100 % por codigo.

  python tools/branding.py        -> assets/branding/icon.png   (512x512, icono del juego)
                                     assets/branding/banner.png (1920x1080, thumbnail/banner)

Todo es procedural (ruido fractal + sombreado de esferas): no usa texturas de terceros, asi que las
imagenes se pueden subir a Roblox sin problemas de licencia. Requiere Pillow y numpy.
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "branding")
FONT_CANDIDATES = [
    r"C:\Windows\Fonts\seguibli.ttf",  # Segoe UI Black Italic
    r"C:\Windows\Fonts\ariblk.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-BoldOblique.ttf",
]


# ------------------------------------------------------------------ utilidades
def fbm(h, w, seed, octaves=6, base=4, persistence=0.55):
    """Ruido fractal 0..1 de tamaño h x w."""
    rng = np.random.default_rng(seed)
    out = np.zeros((h, w), np.float32)
    amp, total, cells = 1.0, 0.0, base
    for _ in range(octaves):
        gh, gw = max(2, cells * h // max(h, w) + 2), max(2, cells * w // max(h, w) + 2)
        grid = (rng.random((gh, gw)) * 255).astype(np.uint8)
        layer = np.asarray(Image.fromarray(grid).resize((w, h), Image.BICUBIC), np.float32) / 255.0
        out += layer * amp
        total += amp
        amp *= persistence
        cells *= 2
    out /= total
    lo, hi = np.percentile(out, 1), np.percentile(out, 99)
    return np.clip((out - lo) / (hi - lo), 0, 1)


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def col(*rgb):
    return np.array(rgb, np.float32) / 255.0


def lerp(a, b, t):
    return a + (b - a) * t[..., None]


def blur(arr, radius):
    """Desenfoque gaussiano de un array float HxW o HxWx3 (0..1)."""
    if arr.ndim == 2:
        img = Image.fromarray(np.clip(arr * 255, 0, 255).astype(np.uint8))
        return np.asarray(img.filter(ImageFilter.GaussianBlur(radius)), np.float32) / 255.0
    return np.stack([blur(arr[..., i], radius) for i in range(3)], -1)


def window(canvas, cx, cy, half):
    """Recorte de la ventana [cx-half, cx+half] dentro del lienzo. Devuelve slices y rejilla local."""
    h, w = canvas.shape[:2]
    x0, x1 = max(0, int(cx - half)), min(w, int(cx + half) + 1)
    y0, y1 = max(0, int(cy - half)), min(h, int(cy + half) + 1)
    ys, xs = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    return (slice(y0, y1), slice(x0, x1)), xs - cx, ys - cy


def add_glow(canvas, cx, cy, radius, color, strength=1.0, power=2.0):
    sl, dx, dy = window(canvas, cx, cy, radius * 3)
    d = np.sqrt(dx * dx + dy * dy) / radius
    canvas[sl] += np.exp(-(d ** power))[..., None] * color * strength


def over(canvas, cx, cy, rgba):
    """Compone una capa RGBA (float, HxWx4) centrada en (cx, cy)."""
    h, w = rgba.shape[:2]
    x0, y0 = int(round(cx - w / 2)), int(round(cy - h / 2))
    H, W = canvas.shape[:2]
    sx0, sy0 = max(0, -x0), max(0, -y0)
    sx1, sy1 = min(w, W - x0), min(h, H - y0)
    if sx1 <= sx0 or sy1 <= sy0:
        return
    src = rgba[sy0:sy1, sx0:sx1]
    dst = canvas[y0 + sy0:y0 + sy1, x0 + sx0:x0 + sx1]
    a = src[..., 3:4]
    dst[:] = dst * (1 - a) + src[..., :3] * a


def downsample(arr, ss):
    h, w = arr.shape[0] // ss, arr.shape[1] // ss
    return arr[:h * ss, :w * ss].reshape(h, ss, w, ss, -1).mean((1, 3))


# ------------------------------------------------------------------ fondo
def background(h, w, seed):
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    v = ys / h
    canvas = lerp(col(5, 7, 24), col(14, 9, 40), v)
    scale = max(h, w)
    n1 = fbm(h, w, seed + 1, base=3)
    n2 = fbm(h, w, seed + 2, base=4)
    n3 = fbm(h, w, seed + 3, base=6)
    detail = fbm(h, w, seed + 4, base=14, octaves=4)
    canvas += (smooth(n1, 0.45, 0.95) * (0.55 + 0.45 * detail))[..., None] * col(120, 50, 235) * 0.75
    canvas += (smooth(n2, 0.5, 0.98) * (0.5 + 0.5 * detail))[..., None] * col(30, 110, 255) * 0.7
    canvas += (smooth(n3, 0.62, 1.0) * detail)[..., None] * col(255, 70, 190) * 0.4
    canvas += (smooth(n1 * n2, 0.42, 0.8))[..., None] * col(90, 220, 255) * 0.25
    # estrellas
    rng = np.random.default_rng(seed + 9)
    count = int(h * w / 900)
    sx, sy = rng.integers(0, w, count), rng.integers(0, h, count)
    bright = rng.random(count) ** 3
    tint = np.stack([0.75 + 0.25 * rng.random(count), 0.8 + 0.2 * rng.random(count), np.ones(count)], -1).astype(np.float32)
    stars = np.zeros((h, w, 3), np.float32)
    stars[sy, sx] = tint * (0.25 + 0.75 * bright)[:, None]
    big = np.zeros((h, w, 3), np.float32)
    sel = bright > 0.55
    big[sy[sel], sx[sel]] = tint[sel]
    canvas += stars + blur(big, scale / 900) * 5 + blur(big, scale / 300) * 9
    return canvas


# ------------------------------------------------------------------ planetas
def surface_terra(n, n2, lat):
    land = smooth(n, 0.5, 0.56)
    ocean = lerp(col(10, 40, 130), col(40, 130, 215), smooth(n, 0.2, 0.5))
    ground = lerp(col(50, 150, 70), col(170, 150, 90), smooth(n2, 0.35, 0.8))
    c = lerp(ocean, ground, land)
    c = lerp(c, col(240, 248, 255), smooth(np.abs(lat), 1.12, 1.3))
    clouds = smooth(n2 * 0.6 + n * 0.4, 0.56, 0.72) * 0.8
    return lerp(c, col(255, 255, 255), clouds), None


def surface_gas(colors, freq=7.0, swirl=1.6):
    def fn(n, n2, lat):
        t = 0.5 + 0.5 * np.sin(lat * freq + (n - 0.5) * swirl * 3)
        c = lerp(colors[0], colors[1], smooth(t, 0.1, 0.9))
        c = lerp(c, colors[2], smooth(n2, 0.55, 0.9) * 0.6)
        return c, None
    return fn


def surface_lava(n, n2, lat):
    rock = lerp(col(28, 16, 18), col(70, 40, 34), n2)
    crack = 1 - smooth(np.abs(n - 0.5), 0.0, 0.045)
    crack2 = 1 - smooth(np.abs(n2 - 0.55), 0.0, 0.03)
    pool = smooth(n2 * n, 0.5, 0.62) * 0.8
    glow = np.clip(crack + crack2 * 0.8 + pool, 0, 1)
    emissive = lerp(col(255, 70, 5), col(255, 190, 70), glow ** 3) * glow[..., None]
    return rock * (1 - glow[..., None] * 0.7), emissive * 0.95


def surface_ice(n, n2, lat):
    c = lerp(col(120, 190, 250), col(235, 248, 255), smooth(n, 0.3, 0.75))
    crack = 1 - smooth(np.abs(n2 - 0.5), 0.0, 0.03)
    return lerp(c, col(60, 130, 230), crack * 0.6), None


def surface_crystal(n, n2, lat):
    c = lerp(col(70, 30, 160), col(190, 110, 255), smooth(n, 0.25, 0.8))
    vein = 1 - smooth(np.abs(n2 - 0.5), 0.0, 0.035)
    return c, (col(230, 170, 255) * vein[..., None]) * 0.7


def surface_rock(n, n2, lat):
    c = lerp(col(85, 85, 95), col(170, 168, 175), smooth(n, 0.25, 0.8))
    crater = smooth(n2, 0.7, 0.78) * (1 - smooth(n2, 0.8, 0.86))
    return c * (1 - crater[..., None] * 0.35), None


def planet(canvas, cx, cy, radius, surface, light, seed, atmosphere=None, tilt=0.0, ring=None, glow=1.0):
    """Dibuja un planeta sombreado. light = direccion (x, y, z) hacia la luz en coordenadas de imagen."""
    ss = 3 if radius < 160 else 2
    L = np.array(light, np.float32)
    L /= np.linalg.norm(L)
    if atmosphere is not None:
        add_glow(canvas, cx, cy, radius * 1.22, atmosphere, 0.5 * glow, power=3.0)
        add_glow(canvas, cx, cy, radius * 1.9, atmosphere, 0.12 * glow)
    back = front = None
    if ring:
        back, front = ring_layers(radius, ring, ss, seed)
        over(canvas, cx, cy, back)

    size = int(radius * 2 + 4) * ss
    ys, xs = np.mgrid[0:size, 0:size].astype(np.float32)
    x = (xs - size / 2 + 0.5) / (radius * ss)
    y = (ys - size / 2 + 0.5) / (radius * ss)
    r2 = x * x + y * y
    inside = r2 < 1
    z = np.sqrt(np.clip(1 - r2, 0, 1))
    # inclinacion del eje
    ct, st = math.cos(tilt), math.sin(tilt)
    xr, yr = x * ct + y * st, -x * st + y * ct
    lat = np.arcsin(np.clip(-yr, -1, 1))
    lon = np.arctan2(xr, z)
    th, tw = (1024, 2048) if radius >= 150 else (512, 1024)
    rng = np.random.default_rng(seed)
    n = fbm(th, tw, seed, base=5, octaves=8)
    n2 = fbm(th, tw, seed + 50, base=9, octaves=7)
    off = rng.random() * 0.48
    u = np.clip(((lon / (2 * math.pi) + 0.25 + off) * tw).astype(np.int32), 0, tw - 1)
    v = np.clip(((lat / math.pi + 0.5) * th).astype(np.int32), 0, th - 1)
    albedo, emissive = surface(n[v, u], n2[v, u], lat)
    diffuse = np.clip(x * L[0] + y * L[1] + z * L[2], 0, 1)
    shade = 0.05 + 0.95 * diffuse ** 0.85
    rgb = albedo * shade[..., None]
    # brillo especular suave
    hx, hy, hz = L[0], L[1], L[2] + 1
    hn = math.sqrt(hx * hx + hy * hy + hz * hz)
    spec = np.clip((x * hx + y * hy + z * hz) / hn, 0, 1) ** 40
    rgb += spec[..., None] * 0.25
    if emissive is not None:
        rgb += emissive
    if atmosphere is not None:
        fresnel = (1 - z) ** 2.5
        rgb += fresnel[..., None] * atmosphere * (0.25 + 0.9 * diffuse[..., None])
    rgba = np.concatenate([rgb, inside[..., None].astype(np.float32)], -1)
    rgba[..., :3] *= rgba[..., 3:4]
    small = downsample(rgba, ss)
    a = np.clip(small[..., 3:4], 1e-4, 1)
    small[..., :3] /= a
    over(canvas, cx, cy, small)
    if front is not None:
        over(canvas, cx, cy, front)


def ring_layers(radius, ring, ss, seed):
    """ring = dict(inner, outer, color, incl (0..1, achatamiento), roll (rad), alpha)."""
    outer = ring["outer"]
    size = int(radius * outer * 2 + 6) * ss
    ys, xs = np.mgrid[0:size, 0:size].astype(np.float32)
    x = (xs - size / 2 + 0.5) / (radius * ss)
    y = (ys - size / 2 + 0.5) / (radius * ss)
    cr, sr = math.cos(ring.get("roll", 0)), math.sin(ring.get("roll", 0))
    xr, yr = x * cr + y * sr, -x * sr + y * cr
    rr = np.sqrt(xr * xr + (yr / ring.get("incl", 0.3)) ** 2)
    t = (rr - ring["inner"]) / (outer - ring["inner"])
    rng = np.random.default_rng(seed + 7)
    profile = np.asarray(Image.fromarray((rng.random((1, 48)) * 255).astype(np.uint8)).resize((512, 1), Image.BICUBIC), np.float32)[0] / 255
    stripes = profile[np.clip((t * 511).astype(np.int32), 0, 511)]
    alpha = smooth(t, 0.0, 0.06) * (1 - smooth(t, 0.92, 1.0)) * (0.35 + 0.65 * stripes) * ring.get("alpha", 0.85)
    alpha *= ((t > 0) & (t < 1))
    gap = 1 - (smooth(t, 0.52, 0.55) * (1 - smooth(t, 0.58, 0.61))) * 0.85
    alpha *= gap
    base = ring["color"]
    rgb = lerp(base * 0.75, np.minimum(base * 1.25, 1.0), stripes)
    layers = []
    for mask in (yr <= 0, yr > 0):
        rgba = np.concatenate([rgb, (alpha * mask)[..., None]], -1).astype(np.float32)
        rgba[..., :3] *= rgba[..., 3:4]
        small = downsample(rgba, ss)
        a = np.clip(small[..., 3:4], 1e-4, 1)
        small[..., :3] /= a
        layers.append(small)
    return layers


def sun(canvas, cx, cy, radius, seed):
    add_glow(canvas, cx, cy, radius * 3.2, col(255, 150, 60), 0.35)
    add_glow(canvas, cx, cy, radius * 1.7, col(255, 200, 110), 0.7)
    sl, dx, dy = window(canvas, cx, cy, radius * 1.1)
    d = np.sqrt(dx * dx + dy * dy) / radius
    n = fbm(dx.shape[0], dx.shape[1], seed, base=10)
    disc = lerp(col(255, 170, 60), col(255, 250, 215), np.clip(1.15 - d + (n - 0.5) * 0.5, 0, 1))
    a = (1 - smooth(d, 0.94, 1.0))[..., None]
    canvas[sl] = canvas[sl] * (1 - a) + disc * 1.25 * a
    # destello de cuatro puntas
    for ang in (0, math.pi / 2):
        sl, dx, dy = window(canvas, cx, cy, radius * 6)
        along = dx * math.cos(ang) + dy * math.sin(ang)
        across = -dx * math.sin(ang) + dy * math.cos(ang)
        streak = np.exp(-(across / (radius * 0.045)) ** 2) * np.exp(-np.abs(along) / (radius * 0.85))
        canvas[sl] += streak[..., None] * col(255, 235, 190) * 0.6


def orbits(canvas, cx, cy, radii, incl, roll, color, width):
    """Elipses luminosas (orbitas) alrededor de (cx, cy)."""
    h, w = canvas.shape[:2]
    ss = 2
    layer = Image.new("L", (w * ss, h * ss), 0)
    draw = ImageDraw.Draw(layer)
    for r in radii:
        pts = []
        for i in range(361):
            a = math.radians(i)
            x, y = math.cos(a) * r, math.sin(a) * r * incl
            pts.append(((cx + x * math.cos(roll) - y * math.sin(roll)) * ss, (cy + x * math.sin(roll) + y * math.cos(roll)) * ss))
        draw.line(pts, fill=255, width=max(1, int(width * ss)))
    line = np.asarray(layer.resize((w, h), Image.LANCZOS), np.float32) / 255
    canvas += line[..., None] * color * 0.75 + blur(line, width * 3)[..., None] * color * 1.4


def orbit_point(cx, cy, r, incl, roll, deg):
    a = math.radians(deg)
    x, y = math.cos(a) * r, math.sin(a) * r * incl
    return cx + x * math.cos(roll) - y * math.sin(roll), cy + x * math.sin(roll) + y * math.cos(roll)


# ------------------------------------------------------------------ titulo
def load_font(size):
    for path in FONT_CANDIDATES:
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def title(canvas, lines, cx, cy, size, angle=-4.0, spacing=0.92):
    h, w = canvas.shape[:2]
    font = load_font(size)
    fill = Image.new("L", (w, h), 0)
    draw = ImageDraw.Draw(fill)
    total = size * spacing * (len(lines) - 1)
    for i, text in enumerate(lines):
        draw.text((cx, cy - total / 2 + i * size * spacing), text, font=font, fill=255, anchor="mm")

    def stroked(width):
        img = Image.new("L", (w, h), 0)
        d = ImageDraw.Draw(img)
        for i, text in enumerate(lines):
            d.text((cx, cy - total / 2 + i * size * spacing), text, font=font, fill=255, anchor="mm",
                   stroke_width=max(1, int(width)), stroke_fill=255)
        return img

    def arr(img):
        return np.asarray(img.rotate(angle, Image.BICUBIC, center=(cx, cy)), np.float32) / 255

    m_fill = arr(fill)
    m_dark = arr(stroked(size * 0.075))
    m_edge = arr(stroked(size * 0.115))
    # sombra y resplandor
    shadow = np.roll(blur(m_edge, size * 0.06), (int(size * 0.07), int(size * 0.03)), (0, 1))
    canvas *= (1 - shadow * 0.75)[..., None]
    canvas += blur(m_edge, size * 0.22)[..., None] * col(50, 110, 255) * 1.1
    canvas += blur(m_edge, size * 0.07)[..., None] * col(110, 190, 255) * 0.8
    # borde luminoso, contorno oscuro y relleno con degradado
    ys = np.mgrid[0:h, 0:w][0].astype(np.float32)
    edge = lerp(col(120, 210, 255), col(150, 90, 255), np.clip((ys - (cy - total / 2 - size * 0.5)) / (total + size), 0, 1))
    canvas[:] = canvas * (1 - m_edge[..., None]) + edge * m_edge[..., None]
    canvas[:] = canvas * (1 - m_dark[..., None]) + col(10, 14, 58) * m_dark[..., None]
    # degradado por linea: blanco arriba, azul hielo abajo
    grad = np.zeros((h, w), np.float32)
    for i in range(len(lines)):
        line_cy = cy - total / 2 + i * size * spacing
        band = np.clip((ys - (line_cy - size * 0.4)) / (size * 0.8), 0, 1)
        sel = np.abs(ys - line_cy) <= size * spacing / 2
        grad[sel] = band[sel]
    # el degradado gira con el texto (si no, se veria una linea horizontal cruzando las letras)
    grad = np.asarray(Image.fromarray(grad, "F").rotate(angle, Image.BICUBIC, center=(cx, cy)), np.float32)
    face = lerp(col(255, 255, 255), col(120, 180, 255), smooth(grad, 0.3, 1.0))
    canvas[:] = canvas * (1 - m_fill[..., None]) + face * 1.25 * m_fill[..., None]


def finish(canvas, path, size=None):
    h, w = canvas.shape[:2]
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.sqrt(((xs - w / 2) / (w / 2)) ** 2 + ((ys - h / 2) / (h / 2)) ** 2)
    canvas = canvas * (1 - smooth(d, 0.75, 1.5) * 0.55)[..., None]
    canvas = canvas * 1.12
    knee = 0.72  # lineal hasta el codo y compresion suave de las altas luces por encima
    canvas = np.where(canvas < knee, canvas, knee + (1 - knee) * (1 - np.exp(-(canvas - knee) / (1 - knee))))
    img = Image.fromarray((np.clip(canvas, 0, 1) ** (1 / 1.08) * 255).astype(np.uint8))
    if size:
        img = img.resize(size, Image.LANCZOS)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)
    print("OK", os.path.relpath(path, ROOT), img.size)


GOLD = [col(250, 205, 120), col(200, 130, 50), col(255, 240, 200)]
JOVIAN = [col(225, 190, 150), col(150, 95, 60), col(250, 235, 210)]
NEBULON = [col(70, 90, 240), col(150, 80, 240), col(120, 220, 255)]


# ------------------------------------------------------------------ icono
def make_icon():
    S = 1024
    c = background(S, S, 11)
    light = (-0.55, -0.6, 0.58)
    # orbitas y mundos pequeños alrededor del planeta protagonista
    ocx, ocy, incl, roll = S * 0.5, S * 0.43, 0.34, math.radians(-16)
    orbits(c, ocx, ocy, [S * 0.36, S * 0.47], incl, roll, col(80, 200, 255), 2.4)
    add_glow(c, ocx, ocy, S * 0.3, col(90, 60, 255), 0.35)
    for r, deg, rad, surf, atmo, seed in [
        (S * 0.47, 205, S * 0.062, surface_lava, col(255, 120, 40), 21),
        (S * 0.36, 318, S * 0.05, surface_ice, col(150, 225, 255), 22),
        (S * 0.47, 338, S * 0.075, surface_crystal, col(190, 120, 255), 23),
    ]:
        px, py = orbit_point(ocx, ocy, r, incl, roll, deg)
        planet(c, px, py, rad, surf, light, seed, atmosphere=atmo)
    planet(c, ocx, ocy, S * 0.245, surface_terra, light, 5, atmosphere=col(90, 180, 255), tilt=0.35,
           ring={"inner": 1.35, "outer": 2.05, "color": col(190, 150, 255), "incl": 0.3, "roll": math.radians(-16), "alpha": 0.9})
    for r, deg, rad, surf, atmo, seed in [
        (S * 0.36, 150, S * 0.07, surface_gas(GOLD), col(255, 210, 120), 24),
        (S * 0.47, 28, S * 0.085, surface_gas(JOVIAN, 9), col(255, 220, 180), 25),
    ]:
        px, py = orbit_point(ocx, ocy, r, incl, roll, deg)
        planet(c, px, py, rad, surf, light, seed, atmosphere=atmo)
    title(c, ["PLANET", "COLLECTOR"], S * 0.5, S * 0.815, int(S * 0.132), angle=-4)
    finish(c, os.path.join(OUT, "icon.png"), (512, 512))


# ------------------------------------------------------------------ banner
def make_banner():
    W, H = 1920, 1080
    c = background(H, W, 42)
    sx, sy = W * 0.5, H * 0.6
    incl, roll = 0.3, math.radians(-7)
    radii = [250, 400, 560, 740, 930]
    orbits(c, sx, sy, radii, incl, roll, col(80, 200, 255), 2.2)
    add_glow(c, sx, sy, 520, col(110, 60, 255), 0.25)

    def lit(px, py):
        dx, dy = sx - px, sy - py
        n = math.hypot(dx, dy) or 1
        return (dx / n, dy / n, 0.45)

    def place(r, deg, rad, surf, atmo, seed, **kw):
        px, py = orbit_point(sx, sy, r, incl, roll, deg)
        planet(c, px, py, rad, surf, lit(px, py), seed, atmosphere=atmo, **kw)

    # mitad lejana de las orbitas (detras del sol)
    place(radii[1], 232, 30, surface_rock, None, 61)
    place(radii[2], 300, 40, surface_ice, col(150, 225, 255), 62)
    place(radii[3], 205, 46, surface_crystal, col(190, 120, 255), 63)
    place(radii[4], 322, 58, surface_gas(NEBULON, 8), col(120, 130, 255), 64,
          ring={"inner": 1.4, "outer": 1.95, "color": col(140, 190, 255), "incl": 0.28, "roll": math.radians(20), "alpha": 0.8})
    sun(c, sx, sy, 100, 7)
    # mitad cercana (delante)
    place(radii[0], 35, 34, surface_lava, col(255, 120, 40), 65)
    place(radii[1], 150, 54, surface_terra, col(90, 180, 255), 66, tilt=0.3)
    place(radii[2], 62, 78, surface_gas(JOVIAN, 9), col(255, 220, 180), 67, tilt=-0.15)
    place(radii[3], 128, 96, surface_gas(GOLD, 6), col(255, 210, 120), 68, tilt=0.2,
          ring={"inner": 1.35, "outer": 2.15, "color": col(255, 215, 140), "incl": 0.3, "roll": math.radians(-14), "alpha": 0.9})
    # planeta protagonista en primer plano (esquina inferior derecha)
    planet(c, W * 0.9, H * 0.88, 300, surface_terra, (-0.75, -0.5, 0.42), 5, atmosphere=col(90, 180, 255), tilt=0.4)
    # y un mundo de lava asomando por la esquina inferior izquierda
    planet(c, W * 0.045, H * 0.93, 210, surface_lava, (0.75, -0.45, 0.45), 77, atmosphere=col(255, 120, 40))
    title(c, ["PLANET COLLECTOR"], W * 0.5, H * 0.19, 158, angle=-3)
    finish(c, os.path.join(OUT, "banner.png"))


if __name__ == "__main__":
    make_icon()
    make_banner()
