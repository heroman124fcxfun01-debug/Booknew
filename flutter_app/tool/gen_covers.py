#!/usr/bin/env python3
"""Vẽ 10 ảnh bìa đóng sách kiểu cổ (tự thiết kế) vào assets/covers/.

Toạ độ thiết kế 200x290, xuất ảnh 400x580. Chạy: python3 tool/gen_covers.py
(cần cairocffi, numpy, opencv). Ô chữ của từng bìa khai ở TEXT_AREAS bên Dart.
"""
import math
import os
import random

import cairocffi as cairo
import cv2
import numpy as np

S = 2  # hệ số xuất ảnh
W, H = 200, 290
PW, PH = W * S, H * S
TAU = math.tau
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'covers')
rng = np.random.default_rng(11)
random.seed(11)
# True khi vẽ bản làm khung cho ảnh bìa gốc: bỏ nhãn tên sách để khỏi ló ra.
FRAME_ONLY = False


def hexrgb(h):
    return np.array([(h >> 16) & 255, (h >> 8) & 255, h & 255], np.float32)


def noise(scale):
    small = rng.random((max(2, PH // scale), max(2, PW // scale))).astype(np.float32)
    return cv2.resize(small, (PW, PH), interpolation=cv2.INTER_CUBIC) - 0.5


def surface_array(surface):
    surface.flush()
    buf = np.frombuffer(surface.get_data(), np.uint8)
    return buf.reshape(PH, surface.get_stride())[:, :PW].astype(np.float32) / 255


def mask(draw):
    """Vẽ một lớp hình thành mặt nạ 0..1."""
    surface = cairo.ImageSurface(cairo.FORMAT_A8, PW, PH)
    c = cairo.Context(surface)
    c.scale(S, S)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    c.set_source_rgba(0, 0, 0, 1)
    draw(c)
    return surface_array(surface).copy()


def base(color, grain=2, rough=14.0, mottling=18.0, sheen=0.16):
    """Nền da/vải: hạt nổi, loang màu và ánh sáng chéo."""
    img = np.ones((PH, PW, 3), np.float32) * hexrgb(color)
    img += (noise(30) * mottling + noise(8) * mottling * 0.6)[..., None]
    bumps = noise(grain * 2) + noise(grain) * 0.5
    emboss = bumps - np.roll(bumps, (2, 2), (0, 1))
    img += (emboss * rough * 2)[..., None]
    y, x = np.mgrid[0:PH, 0:PW].astype(np.float32)
    light = 1 + sheen - sheen * 2.2 * ((x / PW) * 0.45 + (y / PH) * 0.55)
    edge = np.minimum.reduce([x, PW - x, y, PH - y])
    light *= 0.62 + 0.38 * np.clip(edge / 34, 0, 1)
    return img * light[..., None]


def weave(img, strength=9.0):
    y, x = np.mgrid[0:PH, 0:PW]
    img += ((((x // 2) % 2) ^ ((y // 2) % 2)) * strength - strength / 2)[..., None]
    return img


def gilt(img, m, color=0xE2B35A, depth=1.0):
    """Ép kim: chuyển sắc kim loại, gờ nổi và bóng đổ theo mặt nạ."""
    y, x = np.mgrid[0:PH, 0:PW].astype(np.float32)
    wave = np.sin((x * 0.9 + y * 1.3) / 55) * 0.5 + np.sin((x * 1.7 - y) / 90) * 0.5
    tone = hexrgb(color) * (1.0 + 0.26 * wave + noise(3) * 0.28)[..., None]
    soft = cv2.GaussianBlur(m, (0, 0), 1.2)
    bevel = soft - np.roll(soft, (2, 2), (0, 1))
    tone += (bevel * 230 * depth)[..., None]
    shadow = cv2.GaussianBlur(np.roll(m, (4, 3), (0, 1)), (0, 0), 2.0)
    img *= 1 - (shadow * (1 - m) * 0.55 * depth)[..., None]
    a = m[..., None]
    img[:] = img * (1 - a) + tone * a
    return img


def paint(img, m, color, alpha=1.0):
    a = (m * alpha)[..., None]
    img[:] = img * (1 - a) + hexrgb(color) * a
    return img


def jewel(img, cx, cy, r, color):
    """Viên đá quý: đế vàng, mặt cầu bóng."""
    gilt(img, mask(lambda c: (c.arc(cx, cy, r + 1.8, 0, TAU), c.fill())))
    y, x = np.mgrid[0:PH, 0:PW].astype(np.float32)
    x = x / S - cx
    y = y / S - cy
    d = np.sqrt(x * x + y * y) / r
    a = np.clip((1 - d) * r * S, 0, 1)[..., None]
    hl = np.exp(-(((x + r * 0.32) ** 2 + (y + r * 0.34) ** 2) / (r * r * 0.08)))
    low = np.exp(-(((x - r * 0.3) ** 2 + (y - r * 0.35) ** 2) / (r * r * 0.18)))
    tone = hexrgb(color) * (1.15 - 0.75 * np.clip(d, 0, 1) ** 2)[..., None]
    tone += hl[..., None] * 230 + low[..., None] * hexrgb(color) * 0.6
    img[:] = img * (1 - a) + tone * a


def plate(img, x, y, w, h, color, radius=6, border=True):
    """Nhãn da dán để đặt tên sách."""
    if FRAME_ONLY:
        return
    paint(img, mask(lambda c: (rrect(c, x, y, w, h, radius), c.fill())), color, 0.96)
    if border:
        def lines(c):
            for inset, width in ((0, 1.8), (3.6, 0.7)):
                c.set_line_width(width)
                rrect(c, x + inset, y + inset, w - inset * 2, h - inset * 2, max(1, radius - inset))
                c.stroke()
        gilt(img, mask(lines))


def rrect(c, x, y, w, h, r):
    c.new_sub_path()
    c.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    c.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    c.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    c.arc(x + r, y + r, r, math.pi, math.pi * 1.5)
    c.close_path()


def frame(c, inset, width, radius=2):
    c.set_line_width(width)
    rrect(c, inset, inset, W - 2 * inset, H - 2 * inset, radius)
    c.stroke()


def dot(c, x, y, r):
    c.new_sub_path()
    c.arc(x, y, r, 0, TAU)
    c.fill()


def curl(c, x, y, r, start, turns, width):
    """Xoắn ốc thuôn dần."""
    prev = None
    for i in range(61):
        k = i / 60
        a = start + turns * TAU * k
        rr = r * (1 - 0.82 * k)
        p = (x + math.cos(a) * rr, y + math.sin(a) * rr)
        if prev:
            c.set_line_width(width * (1 - 0.65 * k))
            c.move_to(*prev)
            c.line_to(*p)
            c.stroke()
        prev = p


def leaf(c, x, y, angle, length, width, fill=True):
    c.save()
    c.translate(x, y)
    c.rotate(angle)
    c.move_to(0, 0)
    c.curve_to(width, -length * 0.25, width * 0.8, -length * 0.75, 0, -length)
    c.curve_to(-width * 0.8, -length * 0.75, -width, -length * 0.25, 0, 0)
    c.fill() if fill else c.stroke()
    c.restore()


def diamond(c, x, y, r):
    c.move_to(x, y - r)
    c.line_to(x + r, y)
    c.line_to(x, y + r)
    c.line_to(x - r, y)
    c.close_path()
    c.fill()


def corners(c, draw):
    for sx, sy in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
        c.save()
        c.translate(W if sx < 0 else 0, H if sy < 0 else 0)
        c.scale(sx, sy)
        draw(c)
        c.restore()


def arabesque_corner(c):
    curl(c, 30, 30, 15, math.pi, 1.6, 2.6)
    curl(c, 56, 21, 8, math.pi / 2, -1.4, 1.8)
    curl(c, 21, 56, 8, 0, 1.4, 1.8)
    curl(c, 45, 40, 6, -math.pi / 2, 1.3, 1.2)
    curl(c, 40, 46, 6, math.pi, -1.3, 1.2)
    c.set_line_width(1)
    c.move_to(14, 82)
    c.curve_to(17, 40, 40, 17, 82, 14)
    c.stroke()
    for x, y, a in ((68, 17, 1.9), (17, 68, 2.8), (33, 33, -0.8), (20, 20, -0.78)):
        leaf(c, x, y, a, 11, 3.6)
    for i in range(5):
        dot(c, 72 + i * 6, 13.6 - i * 0.1, 1.1 - i * 0.12)
        dot(c, 13.6 - i * 0.1, 72 + i * 6, 1.1 - i * 0.12)


# ------------------------------------------------------------------ 10 bìa

def peacock():
    img = base(0x0F3D2E, rough=20)
    cx, cy = 100, 172
    feathers = []
    for ring, (count, length, spread) in enumerate(((13, 138, 1.55), (11, 104, 1.38), (9, 72, 1.2))):
        for i in range(count):
            a = -spread + 2 * spread * i / (count - 1)
            feathers.append((a, length - abs(a) * (16 - ring * 3), ring))

    def stems(c):
        for a, length, _ in feathers:
            ex, ey = cx + math.sin(a) * length, cy - math.cos(a) * length
            c.set_line_width(0.8)
            c.move_to(cx, cy)
            c.line_to(ex, ey)
            c.stroke()
            for k in range(3, 17):
                t = k / 19
                px, py = cx + (ex - cx) * t, cy + (ey - cy) * t
                for side in (-1, 1):
                    c.set_line_width(0.35)
                    c.move_to(px, py)
                    b = a + side * 0.75
                    c.line_to(px + math.sin(b) * 7 * t, py - math.cos(b) * 7 * t)
                    c.stroke()
    gilt(img, mask(stems), depth=0.7)

    for a, length, ring in feathers:
        ex, ey = cx + math.sin(a) * length, cy - math.cos(a) * length
        size = 9.5 - ring * 1.5
        for scale, color, metal in ((1.0, 0, True), (0.76, 0x14704F, False),
                                    (0.52, 0, True), (0.34, 0x1C4FB5, False)):
            def eye(c, s=scale):
                c.save()
                c.translate(ex, ey)
                c.rotate(a)
                c.scale(size * s * 0.82, size * s * 1.15)
                c.arc(0, 0, 1, 0, TAU)
                c.restore()
                c.fill()
            m = mask(eye)
            gilt(img, m) if metal else paint(img, m, color)
        jewel(img, ex, ey, size * 0.17, 0x35E0E8)

    def body(c):
        c.move_to(90, 186)
        c.curve_to(82, 158, 104, 150, 102, 126)
        c.curve_to(101, 112, 90, 110, 93, 100)
        c.curve_to(96, 90, 110, 92, 112, 101)
        c.line_to(121, 105)
        c.line_to(112, 108)
        c.curve_to(108, 116, 116, 128, 118, 146)
        c.curve_to(124, 168, 114, 186, 90, 186)
        c.fill()
        for x, y in ((92, 80), (101, 77), (110, 80)):
            c.set_line_width(0.9)
            c.move_to(101, 94)
            c.line_to(x, y)
            c.stroke()
            dot(c, x, y, 2)
    gilt(img, mask(body))
    jewel(img, 103, 100, 2.2, 0x1A0A0A)
    for i, (x, y) in enumerate(((100, 150), (106, 163), (99, 172))):
        jewel(img, x, y, 3.2 - i * 0.4, (0x2060D0, 0x10A070, 0x2060D0)[i])

    plate(img, 26, 198, 148, 66, 0x0A2A20)

    def border(c):
        frame(c, 6, 2.6)
        frame(c, 11, 0.8)
        for i in range(30):
            diamond(c, 16 + i * 5.8, 278, 1.6)
            diamond(c, 16 + i * 5.8, 14.5, 1.2)
    gilt(img, mask(border))
    for x, y in ((14, 14), (186, 14), (14, 276), (186, 276)):
        jewel(img, x, y, 3.6, 0xC01830)
    return img


def victorian():
    img = weave(base(0x7A1220, rough=8, mottling=14))
    paint(img, mask(lambda c: (rrect(c, 20, 20, 160, 250, 4), c.fill())), 0x4C0A14, 0.45)

    def ornaments(c):
        frame(c, 6, 3)
        frame(c, 11, 0.8)
        corners(c, arabesque_corner)
        for y, d in ((48, 1), (242, -1)):
            for side in (-1, 1):
                curl(c, 100 + side * 17, y, 12, math.pi / 2 * d, side * d * 1.5, 2)
                curl(c, 100 + side * 36, y + 5 * d, 6, math.pi, side * -1.4, 1.3)
            for i in range(-3, 4):
                leaf(c, 100, y + 4 * d, i * 0.34 + (0 if d > 0 else math.pi), 19 - abs(i) * 2.4, 3.4)
            dot(c, 100, y + 8 * d, 3.4)
        for x in (15.5, 184.5):
            for y in range(96, 200, 11):
                diamond(c, x, y, 2.3)
    gilt(img, mask(ornaments))
    plate(img, 30, 96, 140, 100, 0x14100E, radius=16)
    return img


def rose(c, x, y, r):
    for ring, n in ((1.0, 6), (0.66, 5), (0.38, 3)):
        for i in range(n):
            a = i * TAU / n + ring * 2
            c.set_line_width(1.5)
            c.new_sub_path()
            c.arc(x + math.cos(a) * r * ring * 0.38, y + math.sin(a) * r * ring * 0.38,
                  r * ring * 0.55, a - 1.25, a + 1.25)
            c.stroke()
    dot(c, x, y, r * 0.14)


def briar():
    img = weave(base(0x14305E, rough=9, mottling=14))
    paths = [((100, 286), (20, 250), (58, 190), (22, 140)), ((22, 140), (0, 90), (66, 82), (38, 34)),
             ((100, 286), (180, 250), (142, 190), (178, 140)), ((178, 140), (200, 90), (134, 82), (162, 34)),
             ((38, 34), (60, 6), (90, 40), (100, 28)), ((162, 34), (140, 6), (110, 40), (100, 28))]

    def point(p, t):
        u = 1 - t
        return tuple(u ** 3 * p[0][i] + 3 * u * u * t * p[1][i] + 3 * u * t * t * p[2][i] + t ** 3 * p[3][i]
                     for i in range(2))

    def vines(c):
        for p in paths:
            c.set_line_width(2.4)
            c.move_to(*p[0])
            c.curve_to(*p[1], *p[2], *p[3])
            c.stroke()
            for k in range(1, 8):
                x, y = point(p, k / 8)
                x2, y2 = point(p, k / 8 + 0.02)
                a = math.atan2(y2 - y, x2 - x) + math.pi / 2
                side = 1 if k % 2 else -1
                leaf(c, x, y, a + side * 1.15, 13, 4.6)
                leaf(c, x, y, a - side * 0.5, 6, 1.4)
        for p, t in ((paths[0], 0.62), (paths[2], 0.62)):
            x, y = point(p, t)
            curl(c, x + (13 if x < 100 else -13), y, 11, 0, 1.5 if x < 100 else -1.5, 1.4)
        frame(c, 5, 1.6, 6)
    gilt(img, mask(vines), 0xDDB866)
    for x, y, r in ((38, 34, 17), (162, 34, 17), (23, 140, 13), (177, 140, 13),
                    (66, 252, 19), (134, 252, 19), (100, 28, 11)):
        paint(img, mask(lambda c: (dot(c, x, y, r * 0.95))), 0x0C1F40)
        gilt(img, mask(lambda c: rose(c, x, y, r)), 0xE8C472)
    plate(img, 42, 76, 116, 138, 0x0C1F40, radius=54)
    return img


def morris():
    img = base(0x1F3B2D, grain=1, rough=4, mottling=10, sheen=0.08)

    def tile(draw):
        def all_tiles(c):
            for row in range(-1, 6):
                for col in range(-1, 4):
                    c.save()
                    c.translate(col * 80 + (40 if row % 2 else 0), row * 58)
                    draw(c)
                    c.restore()
        return mask(all_tiles)

    def stems(c):
        c.set_line_width(2.2)
        for side in (-1, 1):
            c.move_to(0, 24)
            c.curve_to(side * 34, 16, side * 46, -18, side * 22, -30)
            c.stroke()
            curl(c, side * 28, -2, 11, 0, side * 1.4, 1.8)
    paint(img, tile(stems), 0x6F9168)

    def leaves(c):
        for side in (-1, 1):
            for x, y, a, l in ((20, 17, 2.2, 25), (33, -2, 1.0, 21), (30, -24, 0.1, 17), (12, 24, 3.3, 18)):
                leaf(c, side * x, y, side * a, l, l * 0.3)
    paint(img, tile(leaves), 0x8DAE74)

    def veins(c):
        c.set_line_width(0.6)
        for side in (-1, 1):
            for x, y, a, l in ((20, 17, 2.2, 25), (33, -2, 1.0, 21), (30, -24, 0.1, 17), (12, 24, 3.3, 18)):
                c.move_to(side * x, y)
                c.line_to(side * x + math.sin(side * a) * l * 0.85, y - math.cos(side * a) * l * 0.85)
                c.stroke()
    paint(img, tile(veins), 0x2C4A33)

    def petals(n, length, width, turn):
        def draw(c):
            for i in range(n):
                leaf(c, 0, 0, i * TAU / n + turn, length, width)
        return draw
    paint(img, tile(petals(8, 18, 7, 0)), 0xD9734E)
    paint(img, tile(petals(8, 12, 4.4, TAU / 16)), 0xF2D3A0)
    paint(img, tile(lambda c: dot(c, 0, 0, 4.6)), 0x7A2D22)

    def small(c):
        for x, y in ((40, 29), (-40, 29)):
            for i in range(5):
                dot(c, x + math.cos(i * TAU / 5) * 4.4, y + math.sin(i * TAU / 5) * 4.4, 3)
    paint(img, tile(small), 0xEFE3C2)
    plate(img, 30, 92, 140, 106, 0xEFE3C2, radius=8, border=False)

    def lines(c):
        for inset, width in ((0, 2.2), (4, 0.8)):
            c.set_line_width(width)
            rrect(c, 30 + inset, 92 + inset, 140 - inset * 2, 106 - inset * 2, 7)
            c.stroke()
        frame(c, 5, 2.2)
    gilt(img, mask(lines))
    return img


def star_shape(c, x, y, r, inner, points, turn=0.0):
    for i in range(points * 2):
        a = turn + i * math.pi / points - math.pi / 2
        rr = r if i % 2 == 0 else r * inner
        p = (x + math.cos(a) * rr, y + math.sin(a) * rr)
        c.line_to(*p) if i else c.move_to(*p)
    c.close_path()


def mandorla(c, x, y, rx, ry, lobes, depth):
    for i in range(241):
        a = i * TAU / 240
        k = 1 + depth * abs(math.sin(a * lobes / 2))
        p = (x + math.cos(a) * rx * k, y + math.sin(a) * ry * k)
        c.line_to(*p) if i else c.move_to(*p)
    c.close_path()


def persian():
    img = base(0x5B2B14, rough=22, mottling=24)
    cx = 100

    def fill_panels(c):
        mandorla(c, cx, 145, 50, 66, 16, 0.08)
        c.fill()
        for y, d in ((55, -1), (235, 1)):
            mandorla(c, cx, y, 11, 14, 8, 0.16)
            c.fill()

        def corner(cc):
            cc.move_to(19, 19)
            cc.line_to(66, 19)
            cc.curve_to(58, 30, 48, 30, 46, 42)
            cc.curve_to(34, 44, 30, 56, 19, 66)
            cc.close_path()
            cc.fill()
        corners(c, corner)
    gilt(img, mask(fill_panels), 0xC9963F, depth=0.8)

    def tooling(c):
        # Hoa văn chìm khắc vào các mảng vàng.
        for r, n in ((44, 20), (30, 14), (17, 9)):
            for i in range(n):
                a = i * TAU / n
                x, y = cx + math.cos(a) * r * 0.86, 145 + math.sin(a) * r * 1.2
                curl(c, x, y, 6.5, a, 1.3 if i % 2 else -1.3, 1.3)
                leaf(c, x, y, a + math.pi / 2, 7, 2)

        def corner(cc):
            curl(cc, 30, 30, 8, math.pi, 1.5, 1.4)
            curl(cc, 46, 25, 4.5, 0, -1.3, 1)
            curl(cc, 25, 46, 4.5, 0, 1.3, 1)
        corners(c, corner)
    paint(img, mask(tooling), 0x3A1608, 0.85)

    paint(img, mask(lambda c: (star_shape(c, cx, 145, 62, 0.82, 16), c.fill())), 0x13294F, 0.0)
    plate(img, 36, 116, 128, 60, 0x13294F, radius=26)

    def border(c):
        frame(c, 5, 2.4)
        frame(c, 9, 0.8)
        frame(c, 16, 1.2)
        for i in range(19):
            for y in (12.5, 277.5):
                star_shape(c, 14 + i * 9.55, y, 2.8, 0.45, 8)
                c.fill()
        for i in range(26):
            for x in (12.5, 187.5):
                star_shape(c, x, 22 + i * 9.85, 2.8, 0.45, 8)
                c.fill()
        c.set_line_width(1.4)
        mandorla(c, cx, 145, 57, 76, 16, 0.08)
        c.stroke()
    gilt(img, mask(border))
    jewel(img, cx, 55, 4, 0x12A0A8)
    jewel(img, cx, 235, 4, 0x12A0A8)
    return img


def treasure():
    img = base(0x4A0D2B, rough=16)

    def bosses(c):
        for inset, width in ((5, 3.4), (26, 2.6)):
            frame(c, inset, width)
        for i in range(34):
            for x in (10, 21):
                dot(c, x, 12 + i * 8.1, 1.7)
                dot(c, W - x, 12 + i * 8.1, 1.7)
        for i in range(19):
            for y in (10, 21):
                dot(c, 27 + i * 8.1, y, 1.7)
                dot(c, 27 + i * 8.1, H - y, 1.7)
        c.set_line_width(0.9)
        for i in range(48):
            a = i * TAU / 48
            r = 76 if i % 2 == 0 else 62
            c.move_to(100 + math.cos(a) * 34, 110 + math.sin(a) * 34)
            c.line_to(100 + math.cos(a) * r, 110 + math.sin(a) * r)
            c.stroke()
        for i in range(8):
            leaf(c, 100, 110, i * TAU / 8, 48, 14)
    gilt(img, mask(bosses))
    for i in range(8):
        a = i * TAU / 8
        jewel(img, 100 + math.sin(a) * 34, 110 - math.cos(a) * 34, 5.4,
              (0x0E8F62, 0x1E55C8)[i % 2])
        jewel(img, 100 + math.sin(a + TAU / 16) * 44, 110 - math.cos(a + TAU / 16) * 44, 2.6, 0xF2EAD8)
    jewel(img, 100, 110, 19, 0xB80F2E)
    for x, y in ((15.5, 15.5), (184.5, 15.5), (15.5, 274.5), (184.5, 274.5)):
        jewel(img, x, y, 8, 0x1E55C8)
    for x, y in ((100, 15.5), (100, 274.5), (15.5, 145), (184.5, 145)):
        jewel(img, x, y, 6, 0x0E8F62)
    plate(img, 34, 188, 132, 68, 0x2A0618)
    return img


def marbled():
    # Giấy vân cẩm thạch: kéo các dải màu bằng những đợt sóng chồng nhau.
    y, x = np.mgrid[0:PH, 0:PW].astype(np.float32)
    x /= S
    y /= S
    u = x + 16 * np.sin(y / 17) + 9 * np.sin((x + y) / 11)
    v = y + 15 * np.sin(u / 14) + 7 * np.sin(u / 5.5 + y / 40)
    v += cv2.GaussianBlur(noise(24), (0, 0), 6) * 60
    colors = np.array([hexrgb(c) for c in (0x17365C, 0xB8432F, 0xE7D3A6, 0x2E6E73,
                                           0xD89B3C, 0x17365C, 0xEDE3CA, 0x7A2436)], np.float32)
    t = (v / 9.0) % len(colors)
    i = t.astype(int)
    f = np.clip((t - i - 0.82) / 0.18, 0, 1)[..., None]
    img = colors[i] * (1 - f) + colors[(i + 1) % len(colors)] * f
    img += (noise(2) * 22)[..., None]
    img *= (1.05 - 0.2 * (y / H))[..., None]
    leather = base(0x3B1E14, rough=20)
    spine = mask(lambda c: (c.rectangle(0, 0, 34, H), c.fill()))
    corner = mask(lambda c: (
        c.move_to(W, 0), c.line_to(W - 46, 0), c.line_to(W, 46), c.close_path(), c.fill(),
        c.move_to(W, H), c.line_to(W - 46, H), c.line_to(W, H - 46), c.close_path(), c.fill()))
    cover = np.clip(spine + corner, 0, 1)[..., None]
    shade = cv2.GaussianBlur(np.roll(cover[..., 0], (3, 6), (0, 1)), (0, 0), 4)
    img *= (1 - shade * 0.45 * (1 - cover[..., 0]))[..., None]
    img = img * (1 - cover) + leather * cover

    def lines(c):
        c.set_line_width(1.1)
        for xx in (30, 37):
            c.move_to(xx, 0)
            c.line_to(xx, H)
            c.stroke()
        for yy in (22, 28, 86, 92, 198, 204, 262, 268):
            c.move_to(4, yy)
            c.line_to(28, yy)
            c.stroke()
        for yy in (57, 145, 233):
            star_shape(c, 16, yy, 9, 0.4, 8)
            c.fill()
        c.move_to(W - 50, 0)
        c.line_to(W, 50)
        c.stroke()
        c.move_to(W - 50, H)
        c.line_to(W, H - 50)
        c.stroke()
    gilt(img, mask(lines))
    plate(img, 52, 58, 132, 96, 0xF1E6CB, radius=3, border=False)

    def label(c):
        for inset, width in ((3, 1.6), (6.5, 0.6)):
            c.set_line_width(width)
            c.rectangle(52 + inset, 58 + inset, 132 - 2 * inset, 96 - 2 * inset)
            c.stroke()
    if not FRAME_ONLY:
        paint(img, mask(label), 0x5A2418)
    return img


def deco():
    img = base(0x12151C, grain=1, rough=6, mottling=8)

    def rays(c):
        cx, cy = 100, 196
        for i in range(-12, 13):
            a = i * 0.128
            c.move_to(cx, cy)
            c.line_to(cx + math.sin(a - 0.03) * 230, cy - math.cos(a - 0.03) * 230)
            c.line_to(cx + math.sin(a + 0.03) * 230, cy - math.cos(a + 0.03) * 230)
            c.close_path()
            c.fill()
    clip = mask(lambda c: (c.rectangle(14, 14, 172, 262), c.fill()))
    gilt(img, mask(rays) * clip * 0.55, 0xD6AE58, depth=0.4)
    # Ba vòng quạt chân bìa.
    paint(img, mask(lambda c: (c.arc(100, 276, 88, math.pi, TAU), c.close_path(), c.fill())), 0x0B0E14)

    def fans(c):
        for r, width in ((88, 4), (76, 1.2), (64, 3), (40, 1.2), (30, 2.6)):
            c.set_line_width(width)
            c.new_sub_path()
            c.arc(100, 276, r, math.pi, TAU)
            c.stroke()
        for i in range(1, 12):
            a = math.pi + i * math.pi / 12
            c.set_line_width(1.2)
            c.move_to(100 + math.cos(a) * 40, 276 + math.sin(a) * 40)
            c.line_to(100 + math.cos(a) * 64, 276 + math.sin(a) * 64)
            c.stroke()
        c.arc(100, 276, 17, math.pi, TAU)
        c.fill()
        frame(c, 7, 2.6, 0)
        frame(c, 12, 0.8, 0)

        def steps(cc):
            for i in range(3):
                d = 17 + i * 6
                cc.set_line_width(1.5)
                cc.move_to(d, 70 - i * 12)
                cc.line_to(d, d)
                cc.line_to(70 - i * 12, d)
                cc.stroke()
        corners(c, steps)
    gilt(img, mask(fans), 0xE5BE66)
    plate(img, 30, 68, 140, 104, 0x0B0E14, radius=2)

    def crown(c):
        diamond(c, 100, 68, 9)
        diamond(c, 100, 172, 9)
        for side in (-1, 1):
            diamond(c, 100 + side * 16, 68, 4)
            diamond(c, 100 + side * 16, 172, 4)
    if not FRAME_ONLY:
        gilt(img, mask(crown))
    return img


def crane(c, x, y, s, flip):
    c.save()
    c.translate(x, y)
    c.scale(s * flip, s)
    for side, length in ((-1, 1.0), (1, 0.86)):
        for i in range(7):
            a = side * (1.55 - i * 0.17) - 0.15
            leaf(c, side * 3, -2 - i * 0.4, a, (38 - i * 1.5) * length, 3.6)
    c.move_to(0, -6)
    c.curve_to(10, 2, 8, 14, -2, 17)
    c.curve_to(-10, 12, -9, 0, 0, -6)
    c.fill()
    c.set_line_width(3)
    c.move_to(1, -3)
    c.curve_to(6, -16, 0, -22, 8, -30)
    c.stroke()
    dot(c, 9, -31, 3)
    c.set_line_width(1.3)
    c.move_to(10, -32)
    c.line_to(20, -36)
    c.stroke()
    for dx in (-5, 1):
        leaf(c, -2, 14, math.pi + dx * 0.07, 14, 3)
        c.set_line_width(0.9)
        c.move_to(dx - 2, 15)
        c.line_to(dx * 2 - 6, 36)
        c.stroke()
    c.restore()


def waves():
    img = weave(base(0x142B4C, rough=7, mottling=12), 7)

    def sea(c):
        r = 20
        for row in range(5):
            y = 228 + row * 16
            for col in range(-1, 7):
                x = col * r * 2 + (r if row % 2 else 0)
                c.new_sub_path()
                c.arc(x, y, r, math.pi, TAU)
                c.close_path()
                c.save()
                c.set_operator(cairo.OPERATOR_CLEAR)
                c.fill()
                c.restore()
                for k in (19, 14, 9, 4):
                    c.set_line_width(1.1)
                    c.new_sub_path()
                    c.arc(x, y, k, math.pi, TAU)
                    c.stroke()
    gilt(img, mask(sea), 0xD9B062, depth=0.6)
    moon = mask(lambda c: dot(c, 134, 66, 40))
    paint(img, moon, 0xF3E3B5)
    img += (moon * noise(14) * 34)[..., None]
    gilt(img, mask(lambda c: (c.set_line_width(1.4), c.arc(134, 66, 45, 0, TAU), c.stroke())))

    def cranes(c):
        crane(c, 72, 78, 1.05, 1)
        crane(c, 150, 118, 0.62, -1)
        crane(c, 36, 34, 0.42, 1)
    m = mask(cranes)
    img *= (1 - cv2.GaussianBlur(np.roll(m, (6, 5), (0, 1)), (0, 0), 3) * 0.5)[..., None]
    gilt(img, m, 0xF0D08A)
    jewel(img, 72 + 9 * 1.05, 78 - 31 * 1.05, 1.6, 0xD0202C)
    plate(img, 28, 148, 144, 68, 0x0C1B33, radius=4)
    gilt(img, mask(lambda c: frame(c, 7, 2.2)))
    return img


def celestial():
    img = base(0x161A45, rough=14, mottling=22)

    def sky(c):
        frame(c, 6, 2.6)
        frame(c, 12, 0.8)
        cx, cy = 100, 92
        for i in range(36):
            a = i * TAU / 36
            r = 62 if i % 3 == 0 else (52 if i % 3 == 1 else 46)
            c.move_to(cx + math.cos(a - 0.05) * 32, cy + math.sin(a - 0.05) * 32)
            c.line_to(cx + math.cos(a) * r, cy + math.sin(a) * r)
            c.line_to(cx + math.cos(a + 0.05) * 32, cy + math.sin(a + 0.05) * 32)
            c.fill()
        for r, width in ((31, 2.2), (68, 1.0), (72, 0.5)):
            c.set_line_width(width)
            c.new_sub_path()
            c.arc(cx, cy, r, 0, TAU)
            c.stroke()
        for x, y, r in ((30, 30, 8), (170, 30, 8), (28, 176, 6), (172, 176, 6), (100, 262, 9)):
            star_shape(c, x, y, r, 0.28, 8)
            c.fill()
        for _ in range(130):
            x, y = random.uniform(16, 184), random.uniform(16, 274)
            if (x - cx) ** 2 + (y - cy) ** 2 > 76 ** 2:
                star_shape(c, x, y, random.uniform(0.8, 2.4), 0.3, 4)
                c.fill()
        for i, k in enumerate((-2, -1, 0, 1, 2)):
            x = 100 + k * 25
            c.new_sub_path()
            c.arc(x, 250 - abs(k) * 3 - 10, 6, 0, TAU)
            c.set_line_width(1)
            c.stroke()
            c.arc(x, 250 - abs(k) * 3 - 10, 6, -math.pi / 2, math.pi / 2,) if k >= 0 else \
                c.arc_negative(x, 250 - abs(k) * 3 - 10, 6, -math.pi / 2, math.pi / 2)
            c.fill()
    gilt(img, mask(sky), 0xE4C272)
    face = mask(lambda c: dot(c, 100, 92, 27))
    gilt(img, face, 0xF0CC70)

    def features(c):
        c.set_line_width(1.2)
        for x in (90, 110):
            c.new_sub_path()
            c.arc(x, 85, 5.5, 0.25, math.pi - 0.25)
            c.stroke()
            c.new_sub_path()
            c.arc(x, 82, 8, math.pi + 0.6, TAU - 0.6)
            c.stroke()
        c.move_to(100, 84)
        c.line_to(97, 98)
        c.line_to(101, 99)
        c.stroke()
        c.arc(100, 101, 8, 0.45, math.pi - 0.45)
        c.stroke()
    paint(img, mask(features), 0x6A4310)
    plate(img, 30, 168, 140, 64, 0x0C0E2C, radius=30)
    return img


COVERS = {
    'khong_tuoc': peacock,
    'vai_do': victorian,
    'hoa_hong': briar,
    'vuon_hoa': morris,
    'ba_tu': persian,
    'dinh_ngoc': treasure,
    'cam_thach': marbled,
    'mat_troi': deco,
    'hac_vang': waves,
    'thien_van': celestial,
}

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for suffix, FRAME_ONLY in (('', False), ('_khung', True)):
        for name, draw in COVERS.items():
            rng = np.random.default_rng(11)
            random.seed(11)
            out = np.clip(draw(), 0, 255).astype(np.uint8)
            cv2.imwrite(os.path.join(OUT, name + suffix + '.jpg'),
                        cv2.cvtColor(out, cv2.COLOR_RGB2BGR),
                        [cv2.IMWRITE_JPEG_QUALITY, 86])
            print(name + suffix)
