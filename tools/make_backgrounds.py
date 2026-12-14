"""Vẽ ảnh nền (thủy mặc, thiên nhiên) cho Booknew. Ảnh tự vẽ, không lấy từ đâu."""
import math
import random
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

W, H = 1080, 2160
OUT = sys.argv[1]


def fractal(n, scale, seed, octaves=5, rough=0.52):
    """Nhiễu 1 chiều mượt, biên độ khoảng -1..1."""
    rng = np.random.default_rng(seed)
    out = np.zeros(n)
    amp, total = 1.0, 0.0
    for o in range(octaves):
        cells = max(2, int(n / (scale / (2 ** o))) + 3)
        pts = rng.uniform(-1, 1, cells)
        x = np.linspace(0, cells - 2, n)
        i = x.astype(int)
        t = x - i
        t = t * t * (3 - 2 * t)
        out += amp * (pts[i] * (1 - t) + pts[i + 1] * t)
        total += amp
        amp *= rough
    return out / total


def noise2d(w, h, cell, seed):
    rng = np.random.default_rng(seed)
    small = rng.uniform(0, 255, (max(2, h // cell), max(2, w // cell))).astype(np.uint8)
    return np.asarray(Image.fromarray(small).resize((w, h), Image.BICUBIC), np.float32) / 255.0


def clouds(cell, seed, stretch=6):
    """Nhiễu kéo dài theo chiều ngang để thành vệt mây."""
    rng = np.random.default_rng(seed)
    small = rng.uniform(0, 255, (max(2, H // cell), max(2, W // (cell * stretch)))).astype(np.uint8)
    return np.asarray(Image.fromarray(small).resize((W, H), Image.BICUBIC), np.float32) / 255.0


def gradient(stops):
    ys = np.linspace(0, 1, H)
    arr = np.zeros((H, 3), np.float32)
    pos = [s[0] for s in stops]
    for c in range(3):
        arr[:, c] = np.interp(ys, pos, [s[1][c] for s in stops])
    return np.repeat(arr[:, None, :], W, axis=1)


def over(base, color, alpha):
    a = alpha[..., None]
    return base * (1 - a) + np.array(color, np.float32) * a


def ridge_mask(base_y, amp, scale, seed, peaks=()):
    line = base_y + fractal(W, scale, seed) * amp
    xs = np.arange(W)
    for cx, height, width in peaks:
        bump = np.exp(-np.abs((xs - cx) / width) ** 1.6)
        line -= bump * height * (1 + 0.18 * fractal(W, 90, seed + int(cx)))
    line += fractal(W, 34, seed + 7, octaves=3) * amp * 0.07
    yy = np.arange(H)[:, None]
    mask = np.clip(yy - line[None, :] + 0.5, 0, 1).astype(np.float32)
    return mask, line


def depth_below(line):
    yy = np.arange(H, dtype=np.float32)[:, None]
    return np.maximum(yy - line[None, :].astype(np.float32), 0)


def ink_layer(base, color, base_y, amp, scale, seed, strength, fade, peaks=()):
    """Một dãy núi mực: đậm ở sống núi, loãng dần xuống chân thành sương."""
    mask, line = ridge_mask(base_y, amp, scale, seed, peaks)
    d = depth_below(line)
    body = np.clip(1 - d / fade, 0, 1) ** 1.35
    edge = np.exp(-d / 14.0)
    wash = 0.72 + 0.55 * noise2d(W, H, 46, seed + 1) * noise2d(W, H, 13, seed + 2)
    alpha = np.clip(mask * (body * strength * wash + edge * 0.22 * strength), 0, 1)
    return over(base, color, alpha)


def paper(seed, tone):
    base = np.ones((H, W, 3), np.float32) * np.array(tone, np.float32)
    grain = noise2d(W, H, 3, seed) - 0.5
    cloud = noise2d(W, H, 240, seed + 1) - 0.5
    return base + (grain * 7 + cloud * 12)[..., None]


def to_image(arr):
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), 'RGB')


def seal(img, x, y, s=64):
    layer = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.rounded_rectangle([x, y, x + s, y + s], radius=10, fill=(168, 44, 32, 225))
    c = (246, 232, 214, 235)
    d.rectangle([x + 13, y + 14, x + s - 13, y + 19], fill=c)
    d.rectangle([x + 13, y + 30, x + s - 13, y + 35], fill=c)
    d.rectangle([x + 29, y + 14, x + 35, y + s - 13], fill=c)
    d.rectangle([x + 13, y + s - 19, x + s - 13, y + s - 13], fill=c)
    img.paste(layer, (0, 0), layer)


def birds(img, items, color):
    layer = Image.new('RGBA', (W * 2, H * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for x, y, s in items:
        x, y, s = x * 2, y * 2, s * 2
        d.arc([x - s, y - s // 3, x, y + s // 2], 200, 330, fill=color, width=5)
        d.arc([x, y - s // 3, x + s, y + s // 2], 210, 340, fill=color, width=5)
    layer = layer.resize((W, H), Image.LANCZOS)
    img.paste(layer, (0, 0), layer)


def save(img, name):
    img.save(f'{OUT}/{name}.jpg', quality=80, progressive=True)


def mountains():
    a = paper(11, (240, 234, 220))
    ink = (38, 44, 46)
    a = ink_layer(a, (120, 130, 134), 930, 70, 420, 3, 0.55, 420,
                  [(250, 300, 150), (840, 210, 120)])
    a = ink_layer(a, (84, 94, 98), 1190, 80, 360, 9, 0.66, 420,
                  [(690, 390, 130), (90, 180, 100)])
    a = ink_layer(a, (54, 64, 66), 1520, 90, 300, 21, 0.80, 430,
                  [(190, 330, 120), (980, 250, 140)])
    a = ink_layer(a, ink, 1900, 90, 260, 33, 0.92, 520, [(820, 260, 150)])
    img = to_image(a)
    birds(img, [(620, 430, 26), (700, 390, 20), (760, 450, 16)], (45, 45, 45, 210))
    seal(img, 930, 170)
    save(img, 'thuy_mac_nui')


def river():
    a = paper(31, (238, 233, 222))
    water_y = 1330
    a = ink_layer(a, (132, 142, 146), 900, 55, 440, 5, 0.55, 330,
                  [(330, 290, 140), (800, 380, 120)])
    a = ink_layer(a, (72, 84, 90), 1130, 60, 330, 15, 0.72, 250,
                  [(80, 300, 130), (960, 210, 160)])
    # Bóng núi phản chiếu rồi phủ nước loãng.
    top = a[water_y - 520:water_y][::-1]
    h = min(top.shape[0], H - water_y)
    ripple = noise2d(W, h, 6, 8)[..., None]
    blend = np.linspace(0.42, 0.0, h)[:, None, None]
    a[water_y:water_y + h] = (a[water_y:water_y + h] * (1 - blend)
                              + top[:h] * blend + (ripple - 0.5) * 9)
    img = to_image(a)
    d = ImageDraw.Draw(img, 'RGBA')
    rnd = random.Random(4)
    for _ in range(90):
        y = rnd.randint(water_y + 20, H - 120)
        x = rnd.randint(-60, W)
        ln = rnd.randint(30, 170)
        d.line([x, y, x + ln, y], fill=(70, 80, 86, rnd.randint(18, 60)), width=rnd.choice([1, 2, 2, 3]))
    # Thuyền nan và người chèo.
    bx, by = 610, 1560
    d.polygon([(bx - 130, by), (bx + 140, by - 6), (bx + 92, by + 30), (bx - 82, by + 32)], fill=(32, 34, 36, 240))
    d.chord([bx - 56, by - 46, bx + 34, by + 36], 180, 360, fill=(52, 54, 56, 230))
    d.line([bx + 92, by - 74, bx + 88, by - 6], fill=(30, 30, 30, 245), width=11)
    d.ellipse([bx + 80, by - 100, bx + 104, by - 76], fill=(30, 30, 30, 245))
    d.polygon([(bx + 60, by - 90), (bx + 124, by - 90), (bx + 92, by - 114)], fill=(30, 30, 30, 245))
    d.line([bx + 92, by - 56, bx + 190, by + 40], fill=(30, 30, 30, 230), width=5)
    for i in range(5):
        d.line([bx - 110 + i * 14, by + 46 + i * 13, bx + 110 - i * 18, by + 46 + i * 13], fill=(40, 46, 50, 90 - i * 16), width=4)
    birds(img, [(300, 470, 22), (360, 500, 16)], (50, 50, 50, 190))
    seal(img, 90, 180)
    save(img, 'thuy_mac_song')


def brush(draw, pts, widths, fill):
    """Nét bút: chuỗi hình tròn đổi cỡ dọc theo đường cong."""
    n = len(pts)
    for i in range(n - 1):
        x0, y0 = pts[i]
        x1, y1 = pts[i + 1]
        w0, w1 = widths[i], widths[i + 1]
        steps = max(2, int(math.hypot(x1 - x0, y1 - y0) / 3))
        for s in range(steps):
            t = s / steps
            x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            r = (w0 + (w1 - w0) * t) / 2
            draw.ellipse([x - r, y - r, x + r, y + r], fill=fill)


def leaf(draw, x, y, angle, length, width, fill):
    dx, dy = math.cos(angle), math.sin(angle)
    pts, widths = [], []
    for i in range(9):
        t = i / 8
        bend = math.sin(t * math.pi) * length * 0.07
        pts.append((x + dx * length * t - dy * bend, y + dy * length * t + dx * bend))
        widths.append(max(1.0, width * math.sin(math.pi * min(0.97, t * 0.82 + 0.08)) ** 1.2 * (1 - 0.5 * t)))
    brush(draw, pts, widths, fill)


def bamboo():
    base = to_image(paper(41, (241, 236, 222)))
    rnd = random.Random(7)

    def plant(layer_alpha, scale, stalks, tone, blur):
        layer = Image.new('L', (W, H), 0)
        d = ImageDraw.Draw(layer)
        for x0, lean, top in stalks:
            y = H + 40
            x = x0
            seg = 0
            while y > top:
                ln = rnd.randint(250, 340)
                nx = x + lean * ln / 300 + rnd.uniform(-6, 6)
                ny = y - ln
                w = max(9, (46 - seg * 3.6) * scale)
                brush(d, [(x, y - 9), ((x + nx) / 2, (y + ny) / 2), (nx, ny + 9)], [w, w * 0.86, w * 0.94], layer_alpha)
                brush(d, [(nx - w * 0.7, ny + 3), (nx + w * 0.7, ny - 1)], [10 * scale, 7 * scale], min(255, layer_alpha + 40))
                if seg >= 2 and rnd.random() < 0.85:
                    side = rnd.choice([-1, 1])
                    bx, by = nx + side * rnd.randint(70, 170), ny - rnd.randint(30, 130)
                    brush(d, [(nx, ny), ((nx + bx) / 2, (ny + by) / 2 - 14), (bx, by)], [9 * scale, 6 * scale, 4 * scale], layer_alpha)
                    for _ in range(rnd.randint(4, 7)):
                        ang = math.pi / 2 + side * -rnd.uniform(0.25, 1.25)
                        leaf(d, bx + rnd.randint(-30, 30), by + rnd.randint(-20, 30), ang,
                             rnd.randint(120, 230) * scale, rnd.randint(26, 40) * scale, min(255, layer_alpha + rnd.randint(-30, 30)))
                x, y = nx, ny
                seg += 1
        if blur:
            layer = layer.filter(ImageFilter.GaussianBlur(blur))
        grain = Image.fromarray((150 + 105 * noise2d(W, H, 9, 5)).astype(np.uint8))
        layer = ImageChops.multiply(layer, grain)
        base.paste(Image.new('RGB', (W, H), tone), (0, 0), layer)

    plant(115, 0.62, [(720, 10, 560), (870, 24, 380)], (112, 126, 114), 3)
    plant(255, 1.0, [(150, 22, 250), (320, -8, 760), (990, -28, 1180)], (38, 50, 42), 0.8)
    seal(base, 930, 190)
    save(base, 'thuy_mac_truc')


def sunrise():
    a = gradient([(0, (58, 74, 122)), (0.22, (132, 116, 160)), (0.40, (236, 156, 128)),
                  (0.50, (252, 206, 150)), (1, (252, 214, 170))])
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    dist = np.hypot(xx - 700, yy - 860)
    a = over(a, (255, 226, 176), np.clip(np.exp(-dist / 260.0), 0, 0.85))
    a = over(a, (255, 246, 222), np.clip(96 - dist + 0.5, 0, 1))
    cloud = clouds(70, 3) * clouds(22, 4)
    band = np.exp(-((yy - 560) / 190.0) ** 2)
    a = over(a, (255, 208, 184), np.clip((cloud - 0.22) * 1.5, 0, 0.6) * band)
    layers = [((168, 130, 158), 1060, 90, [(230, 190, 170), (900, 150, 150)]),
              ((124, 100, 138), 1240, 90, [(640, 210, 180)]),
              ((88, 76, 114), 1430, 100, [(120, 230, 160), (980, 190, 130)]),
              ((58, 54, 88), 1650, 100, [(520, 190, 190)]),
              ((34, 36, 62), 1900, 90, [(860, 200, 170)])]
    for i, (color, y, amp, peaks) in enumerate(layers):
        mask, line = ridge_mask(y, amp, 380 - i * 40, 50 + i * 3, peaks)
        d = depth_below(line)
        a = over(a, color, mask)
        a = over(a, (232, 172, 156), mask * np.clip(d / 330.0, 0, 1) * (0.42 - i * 0.07))
    save(to_image(a), 'binh_minh_nui')


def pine(draw, x, base, height, fill):
    draw.line([x, base, x, base - height], fill=fill, width=max(2, height // 40))
    tiers = 11
    for i in range(tiers):
        t = i / tiers
        y = base - height + t * height * 0.9
        half = height * (0.035 + 0.20 * t)
        draw.polygon([(x, y - height * 0.07), (x - half, y + height * 0.07), (x + half, y + height * 0.07)], fill=fill)


def yy_all():
    return np.repeat(np.arange(H, dtype=np.float32)[:, None], W, axis=1)


def forest():
    a = gradient([(0, (176, 200, 200)), (0.42, (222, 232, 224)), (1, (206, 220, 210))])
    rnd = random.Random(12)
    layers = [((150, 176, 170), 1010, 150, 46), ((112, 146, 136), 1230, 210, 36),
              ((76, 114, 100), 1500, 300, 28), ((45, 80, 66), 1790, 400, 20), ((24, 50, 40), 2060, 540, 14)]
    for i, (color, y, height, count) in enumerate(layers):
        mask, line = ridge_mask(y, 70, 420, 70 + i)
        layer = Image.new('L', (W * 2, H * 2), 0)
        d = ImageDraw.Draw(layer)
        for k in range(count):
            x = int((k + rnd.uniform(0.1, 0.9)) * W / count)
            ground = line[min(W - 1, max(0, x))]
            pine(d, x * 2, int(ground + 40) * 2, int(height * rnd.uniform(0.6, 1.15)) * 2, 255)
        trees = np.asarray(layer.resize((W, H), Image.LANCZOS), np.float32) / 255.0
        a = over(a, color, np.maximum(mask, trees))
        d_below = depth_below(line)
        mist = np.clip(d_below / 210.0, 0, 1) * (0.55 + 0.45 * noise2d(W, H, 150, 90 + i))
        a = over(a, (218, 230, 222), np.maximum(mask, trees) * mist * max(0.0, 0.80 - i * 0.17))
    foot = np.clip((yy_all() - 1980) / 90.0, 0, 1)
    a = over(a, (24, 50, 40), foot)
    save(to_image(a), 'rung_thong_suong')


def sea():
    horizon = 1180
    a = gradient([(0, (38, 48, 92)), (0.24, (110, 84, 142)), (0.42, (224, 112, 110)),
                  (horizon / H, (250, 182, 112)), (horizon / H + 0.001, (132, 92, 116)),
                  (0.72, (58, 62, 104)), (1, (18, 26, 52))])
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    dist = np.hypot(xx - 540, yy - (horizon - 70))
    sky = (yy < horizon).astype(np.float32)
    a = over(a, (255, 196, 118), np.clip(np.exp(-dist / 230.0), 0, 0.8) * sky)
    a = over(a, (255, 232, 178), np.clip(118 - dist + 0.5, 0, 1) * sky)
    cloud = clouds(90, 61) * clouds(26, 62)
    band = np.exp(-((yy - 640) / 230.0) ** 2)
    a = over(a, (248, 150, 128), np.clip((cloud - 0.20) * 1.7, 0, 0.65) * band)
    img = to_image(a)
    d = ImageDraw.Draw(img, 'RGBA')
    rnd = random.Random(9)
    for _ in range(900):
        t = rnd.random() ** 1.5
        y = int(horizon + 6 + t * (H - horizon - 20))
        spread = 80 + t * 420
        if rnd.random() < 0.45:
            x = int(rnd.gauss(540, spread * 0.36))
            color = (255, 204, 138, rnd.randint(70, 190))
        else:
            x = rnd.randint(-40, W)
            color = (150, 140, 190, rnd.randint(16, 70))
        ln = int(rnd.uniform(12, 30) + t * 70)
        d.line([x - ln // 2, y, x + ln // 2, y], fill=color, width=max(2, int(2 + t * 5)))
    mask, _ = ridge_mask(horizon + 6, 6, 200, 88, [(60, 120, 170)])
    mask[horizon + 6:] = 0
    a = over(np.asarray(img, np.float32), (52, 40, 70), mask)
    img = to_image(a)
    birds(img, [(230, 720, 26), (310, 680, 19), (180, 800, 15)], (44, 34, 62, 220))
    save(img, 'bien_hoang_hon')


mountains()
river()
bamboo()
sunrise()
forest()
sea()
