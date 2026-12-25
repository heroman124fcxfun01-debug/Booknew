#!/usr/bin/env python3
"""Vẽ bàn học thư sinh cho chế độ "Thẻ bài" vào assets/desk/.

Chạy: python3 tool/gen_desk.py  (cần cairocffi, numpy, opencv).
desk.jpg: mặt bàn gỗ; inkstone.png: nghiên + thỏi mực; brush.png: bút lông
gác trên giá hình núi. Hai món sau nền trong suốt, nhìn từ trên xuống.
"""
import math
import os
import random

import cairocffi as cairo
import cv2
import numpy as np

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'desk')
TAU = math.tau
random.seed(5)


def rgb(h, a=1.0):
    return ((h >> 16 & 255) / 255, (h >> 8 & 255) / 255, (h & 255) / 255, a)


def array(surface):
    surface.flush()
    w, h = surface.get_width(), surface.get_height()
    buf = np.frombuffer(surface.get_data(), np.uint8)
    return buf.reshape(h, surface.get_stride() // 4, 4)[:, :w].copy()


def linear(x0, y0, x1, y1, *stops):
    g = cairo.LinearGradient(x0, y0, x1, y1)
    for at, color, *a in stops:
        g.add_color_stop_rgba(at, *rgb(color, *a))
    return g


def radial(cx, cy, r, *stops):
    g = cairo.RadialGradient(cx, cy, 0, cx, cy, r)
    for at, color, *a in stops:
        g.add_color_stop_rgba(at, *rgb(color, *a))
    return g


def rounded(c, x, y, w, h, r):
    c.new_sub_path()
    c.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    c.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    c.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    c.arc(x + r, y + r, r, math.pi, math.pi * 1.5)
    c.close_path()


def fill(c, source):
    if isinstance(source, int):
        c.set_source_rgba(*rgb(source))
    else:
        c.set_source(source)
    c.fill_preserve()


def stroke(c, color, width, a=1.0):
    c.set_source_rgba(*rgb(color, a))
    c.set_line_width(width)
    c.stroke()


def desk():
    w, h = 900, 1100
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
    c = cairo.Context(s)
    plank = w / 4
    for i in range(4):
        x = i * plank
        tone = [0x7A4A2A, 0x6E4125, 0x754628, 0x693D22][i]
        c.rectangle(x, 0, plank, h)
        c.set_source_rgba(*rgb(tone))
        c.fill()
        c.save()
        c.rectangle(x, 0, plank, h)
        c.clip()
        at = x
        while at < x + plank:
            wave = random.uniform(-14, 14)
            c.move_to(at, 0)
            c.curve_to(at + wave, h * .33, at - wave, h * .66, at + wave / 3, h)
            color = 0xD59B62 if random.random() < .25 else 0x2A1408
            stroke(c, color, random.uniform(.8, 4), random.uniform(.07, .28))
            at += random.uniform(3, 10)
        c.restore()
        c.move_to(x, 0)
        c.line_to(x, h)
        stroke(c, 0x1E0E05, 3, .75)
        c.move_to(x + 3, 0)
        c.line_to(x + 3, h)
        stroke(c, 0xE0AA72, 1.5, .25)
    # Ánh sáng cửa sổ rọi từ góc trên trái, bốn mép tối dần.
    c.rectangle(0, 0, w, h)
    c.set_source(radial(w * .34, h * .26, h * .7, (0, 0xFFD9A0, .26), (1, 0xFFD9A0, 0)))
    c.fill()
    c.rectangle(0, 0, w, h)
    c.set_source(radial(w / 2, h * .46, h * .68, (0, 0x000000, 0), (.6, 0x000000, .05),
                        (1, 0x000000, .55)))
    c.fill()
    img = array(s)[:, :, :3]
    noise = np.random.default_rng(3).normal(0, 4, (h, w, 1))
    img = np.clip(img + noise, 0, 255).astype(np.uint8)
    cv2.imwrite(os.path.join(OUT, 'desk.jpg'), img, [cv2.IMWRITE_JPEG_QUALITY, 82])


def item(name, w, h, draw):
    """Vẽ món đồ rồi lót bóng đổ mềm lệch xuống phải."""
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
    c = cairo.Context(s)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    draw(c)
    top = array(s).astype(np.float32) / 255  # BGRA nhân sẵn alpha
    move = np.float32([[1, 0, 12], [0, 1, 16]])
    shadow = cv2.warpAffine(cv2.GaussianBlur(top[:, :, 3], (0, 0), 9), move, (w, h)) * .55
    alpha = top[:, :, 3] + shadow * (1 - top[:, :, 3])
    color = top[:, :, :3] / np.maximum(alpha, 1e-4)[:, :, None]
    out = np.dstack([color, alpha])
    cv2.imwrite(os.path.join(OUT, name), np.clip(out * 255, 0, 255).astype(np.uint8))


def inkstone(c):
    # Đế đá và gờ.
    rounded(c, 20, 40, 250, 370, 46)
    fill(c, linear(20, 40, 270, 410, (0, 0x4A4B52), (.5, 0x2B2C32), (1, 0x141519)))
    stroke(c, 0x8D8F99, 3, .7)
    rounded(c, 40, 60, 210, 330, 34)
    fill(c, linear(40, 60, 250, 390, (0, 0x1B1C21), (1, 0x383A42)))
    stroke(c, 0x05060A, 3, .9)
    # Ao mực hình bán nguyệt ở đầu nghiên.
    c.new_path()
    c.arc(145, 165, 82, math.pi, TAU)
    c.curve_to(195, 195, 95, 195, 63, 165)
    c.close_path()
    fill(c, radial(125, 130, 110, (0, 0x1B1D27), (1, 0x020306)))
    stroke(c, 0x767986, 2.5, .8)
    c.new_path()
    c.arc(145, 165, 62, math.pi * 1.12, math.pi * 1.45)
    stroke(c, 0xC9D4F0, 5, .45)
    # Mặt mài loang mực.
    c.save()
    c.translate(140, 300)
    c.scale(1, .72)
    c.arc(0, 0, 86, 0, TAU)
    c.restore()
    fill(c, radial(150, 300, 90, (0, 0x06070B, .95), (.7, 0x0C0E15, .7), (1, 0x0C0E15, 0)))
    c.new_path()
    # Thỏi mực đang mài, đặt chéo.
    c.save()
    c.translate(182, 292)
    c.rotate(.5)
    rounded(c, -34, -112, 68, 224, 10)
    fill(c, linear(-34, 0, 34, 0, (0, 0x25232A), (.35, 0x4A4650), (1, 0x0B0A0E)))
    stroke(c, 0x000000, 2.5)
    rounded(c, -24, -100, 48, 172, 7)
    stroke(c, 0xD9B15A, 3)
    # Hoa văn mây mạ vàng.
    for y in (-66, -20, 26):
        c.new_path()
        c.arc(-7, y, 11, math.pi * .2, math.pi * 1.7)
        c.arc(9, y + 8, 9, math.pi * 1.2, math.pi * 2.6)
        stroke(c, 0xE6C375, 2.6)
    rounded(c, -34, 82, 68, 30, 8)
    fill(c, 0x0A090D)
    c.new_path()
    c.restore()


def brush(c):
    # Giá bút hình ba ngọn núi bằng sứ men ngọc.
    c.new_path()
    c.move_to(26, 430)
    c.curve_to(50, 420, 52, 350, 76, 350)
    c.curve_to(96, 350, 96, 400, 112, 396)
    c.curve_to(126, 392, 122, 318, 148, 318)
    c.curve_to(174, 318, 172, 396, 190, 398)
    c.curve_to(206, 400, 204, 356, 224, 356)
    c.curve_to(246, 356, 246, 420, 272, 434)
    c.curve_to(200, 468, 100, 468, 26, 430)
    c.close_path()
    fill(c, linear(26, 320, 272, 460, (0, 0xBFE0CF), (.5, 0x6FA48E), (1, 0x33604F)))
    stroke(c, 0x1E3D31, 3)
    c.new_path()

    def pen(x, y, angle, length, wood, tip):
        c.save()
        c.translate(x, y)
        c.rotate(angle)
        half = length / 2
        rounded(c, -13, -half, 26, length - 150, 10)
        fill(c, linear(-13, 0, 13, 0, (0, wood[0]), (.4, wood[1]), (1, wood[2])))
        stroke(c, 0x2A1606, 2)
        # Đốt trúc và nút treo đầu cán.
        for k in (.18, .46, .74):
            yk = -half + (length - 150) * k
            c.new_path()
            c.move_to(-13, yk)
            c.line_to(13, yk)
            stroke(c, 0x3A2108, 3, .75)
        c.new_path()
        c.arc(0, -half - 20, 16, 0, TAU)
        stroke(c, 0xA3231F, 5)
        rounded(c, -17, -half - 4, 34, 30, 7)
        fill(c, 0x2A1A14)
        # Khâu bút và ngọn lông thấm mực.
        ferrule = half - 150
        rounded(c, -18, ferrule - 8, 36, 52, 8)
        fill(c, linear(-18, 0, 18, 0, (0, 0x6E4A18), (.4, 0xF0CF7A), (1, 0x6E4A18)))
        stroke(c, 0x3A2708, 2)
        c.new_path()
        c.move_to(-17, ferrule + 44)
        c.curve_to(-34, ferrule + 92, -10, ferrule + 122, 0, half + 20)
        c.curve_to(10, ferrule + 122, 34, ferrule + 92, 17, ferrule + 44)
        c.close_path()
        fill(c, linear(0, ferrule + 44, 0, half + 20, (0, tip), (.5, 0x3B332E), (1, 0x050405)))
        stroke(c, 0x1A120C, 1.5, .7)
        for k in (-9, -3, 4, 10):
            c.new_path()
            c.move_to(k, ferrule + 50)
            c.curve_to(k * 1.6, ferrule + 100, k * .5, ferrule + 130, 0, half + 16)
            stroke(c, 0xFFF4DE, 1, .28)
        c.new_path()
        c.restore()

    pen(112, 392, .13, 620, (0x8A5A1F, 0xE3B564, 0x6B4214), 0xF3E9D2)
    pen(200, 420, -.10, 540, (0x3C1C12, 0x8E4A30, 0x2A120B), 0xD9C4A0)


os.makedirs(OUT, exist_ok=True)
desk()
item('inkstone.png', 300, 460, inkstone)
item('brush.png', 300, 780, brush)
