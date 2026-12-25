#!/usr/bin/env python3
"""Tự soạn và tổng hợp nhạc mở đầu, nhạc giữa chương, nhạc kết chương.

6 phong cách x 3 đoạn. Không dùng bản thu nào có sẵn. Chạy:
python3 tool/gen_music.py   (cần numpy và ffmpeg)
"""
import os
import subprocess

import numpy as np

SR = 32000
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets')
rng = np.random.default_rng(9)


def hz(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def times(sec):
    return np.arange(int(sec * SR)) / SR


def fade(x, attack, release):
    a, r = int(attack * SR), min(int(release * SR), len(x))
    if a:
        x[:a] *= np.linspace(0, 1, a)[:len(x[:a])]
    if r:
        x[-r:] *= np.linspace(1, 0, r)
    return x


def pluck(m, sec=2.4):
    """Dây gảy (đàn tranh) theo Karplus-Strong."""
    f, n = hz(m), int(sec * SR)
    period = int(SR / f)
    buf = np.convolve(rng.uniform(-1, 1, period), [.5, .5], 'same')
    out = np.empty(n)
    for i in range(0, n, period):
        out[i:i + period] = buf[:n - i]
        buf = .996 * (.5 * buf + .5 * np.roll(buf, -1))
    return fade(out, .002, .3) * .7


def flute(m, sec):
    t = times(sec)
    vib = 1 + .006 * np.sin(2 * np.pi * 5.2 * t) * np.minimum(1, t * 1.5)
    ph = 2 * np.pi * np.cumsum(hz(m) * vib) / SR
    breath = np.convolve(rng.normal(0, 1, len(t)), np.ones(6) / 6, 'same')
    x = np.sin(ph) + .28 * np.sin(2 * ph) + .08 * np.sin(3 * ph) + .05 * breath
    return fade(x, .12, .35) * .35


def bell(m, sec=4.0):
    t = times(sec)
    x = sum(a * np.sin(2 * np.pi * hz(m) * k * t) * np.exp(-t * d)
            for k, a, d in ((1, 1, 1.1), (2.76, .45, 2.2), (5.4, .2, 3.5)))
    return fade(x, .003, .4) * .3


def piano(m, sec=2.8):
    t = times(sec)
    x = sum(np.sin(2 * np.pi * hz(m) * k * t * (1 + .0004 * k * k))
            * np.exp(-t * (1.1 + .7 * k)) / k ** 1.4 for k in range(1, 6))
    return fade(x, .006, .5) * .55


def pad(m, sec):
    t = times(sec)
    x = sum(np.sin(2 * np.pi * hz(m) * d * t + i)
            + .3 * np.sin(4 * np.pi * hz(m) * d * t)
            for i, d in enumerate((.996, 1, 1.004)))
    return fade(x, min(1.4, sec / 3), min(1.8, sec / 2)) * .1


def horn(m, sec):
    t = times(sec)
    x = sum(np.sin(2 * np.pi * hz(m) * k * t) / k ** 1.2 for k in range(1, 8))
    return fade(x, .09, .25) * .16


def drum(f=62, sec=.9, punch=1.0):
    t = times(sec)
    ph = 2 * np.pi * np.cumsum(f * (1 + 1.2 * np.exp(-t * 30))) / SR
    skin = rng.normal(0, 1, len(t)) * np.exp(-t * 60) * .25
    return fade((np.sin(ph) * np.exp(-t * 5) + skin) * punch, .002, .1) * .8


def hat():
    t = times(.08)
    return np.diff(rng.normal(0, 1, len(t) + 1)) * np.exp(-t * 70) * .09


class Song:
    def __init__(self, sec, loop=False):
        self.n, self.loop = int(sec * SR), loop
        self.x = np.zeros(self.n + 6 * SR)

    def add(self, at, wave, gain=1.0):
        i = int(at * SR)
        if i < self.n:
            wave = wave[:len(self.x) - i]
            self.x[i:i + len(wave)] += wave * gain

    def save(self, path, peak):
        x = self.x[:self.n].copy()
        # Tiếng vang nhẹ cho đỡ khô.
        wet = self.x.copy()
        for delay, g in ((.083, .28), (.137, .2), (.211, .15), (.317, .1)):
            d = int(delay * SR)
            wet[d:] += self.x[:-d] * g
        x = wet[:self.n]
        if self.loop:  # đuôi vang gối lên đầu để lặp không bị khựng
            tail = wet[self.n:]
            x[:len(tail)] += tail[:self.n]
            fade(x, .02, .02)
        else:
            fade(x, .02, 1.2)
        x = x / np.abs(x).max() * peak
        os.makedirs(os.path.dirname(path), exist_ok=True)
        subprocess.run(
            ['ffmpeg', '-y', '-loglevel', 'error', '-f', 's16le', '-ar', str(SR),
             '-ac', '1', '-i', '-', '-b:a', '64k', path],
            input=(x * 32767).astype('<i2').tobytes(), check=True)


# Mỗi phong cách: thang âm, hợp âm nền, nhạc cụ chính, nhịp.
STYLES = {
    'co_trang': dict(scale=[62, 64, 66, 69, 71, 74, 76, 78, 81],
                     roots=[50, 57, 59, 55], lead=pluck, beat=.5),
    'tien_hiep': dict(scale=[69, 72, 74, 76, 79, 81, 84, 86],
                      roots=[57, 53, 55, 52], lead=flute, beat=.8),
    'sa_truong': dict(scale=[50, 53, 55, 57, 60, 62, 65, 67],
                      roots=[38, 38, 46, 45], lead=horn, beat=.45),
    'lang_man': dict(scale=[65, 67, 69, 72, 74, 77, 79, 81],
                     roots=[53, 50, 46, 48], lead=piano, beat=.55),
    'u_am': dict(scale=[57, 59, 60, 63, 64, 68, 69, 72],
                 roots=[33, 33, 39, 32], lead=bell, beat=1.3),
    'lofi': dict(scale=[60, 63, 65, 67, 70, 72, 75, 77],
                 roots=[48, 44, 46, 43], lead=piano, beat=.75),
}


def note(lead, m, sec):
    if lead in (flute, horn):
        return lead(m, sec)
    return lead(m)


def backing(song, name, root, at, sec, level=1.0):
    for i in (0, 7, 12):
        song.add(at, pad(root + i, sec + .8), level)
    if name == 'sa_truong':
        for k in np.arange(0, sec, .9):
            song.add(at + k, drum(), .7 * level)
            song.add(at + k + .45, drum(90, .5), .35 * level)
    if name == 'lofi':
        for k in np.arange(0, sec, 1.5):
            song.add(at + k, drum(55, .5), .45 * level)
            song.add(at + k + .75, hat(), level)
            song.add(at + k + 1.125, hat(), .6 * level)
    if name in ('co_trang', 'lang_man'):
        for i, step in enumerate((0, 7, 12, 16 if name == 'lang_man' else 19)):
            inst = pluck if name == 'co_trang' else piano
            song.add(at + i * .28, inst(root + step), .28 * level)


def melody(song, s, name, at, until, gain=1.0):
    scale, i = s['scale'], 2
    while at < until:
        length = s['beat'] * (2 if rng.random() < .25 else 1)
        i = int(np.clip(i + rng.choice([-2, -1, 1, 1, 2]), 0, len(scale) - 1))
        song.add(at, note(s['lead'], scale[i], length * 1.15), gain)
        at += length


for name, s in STYLES.items():
    scale, roots, lead = s['scale'], s['roots'], s['lead']

    intro = Song(8.0)
    backing(intro, name, roots[0], 0, 7)
    if name == 'co_trang':  # vuốt dây đi lên
        for i, m in enumerate(scale):
            intro.add(.1 + i * .09, pluck(m), .5)
    if name == 'tien_hiep':
        intro.add(0, bell(scale[-3]), .8)
    if name == 'sa_truong':  # hồi trống dồn
        for i, k in enumerate(np.cumsum(np.linspace(.3, .08, 10))):
            intro.add(k - .3, drum(70), .4 + i * .06)
    melody(intro, s, name, 1.6, 6.2)
    intro.add(6.3, note(lead, scale[5 if len(scale) > 5 else -1], 1.6))
    intro.save(f'{ROOT}/jingles/intro_{name}.mp3', .8)

    outro = Song(6.5)
    backing(outro, name, roots[0], 0, 5.5)
    at = .1
    for m in (scale[4], scale[3], scale[2], scale[1]):
        outro.add(at, note(lead, m, s['beat'] * 1.3))
        at += min(.75, s['beat'] * 1.1)
    outro.add(at, note(lead, scale[0], 2.4))
    outro.add(at + .1, bell(roots[0] + 24), .5)
    if name == 'sa_truong':
        outro.add(at, drum(50, 1.4), 1.1)
    outro.save(f'{ROOT}/jingles/outro_{name}.mp3', .75)

    loop = Song(32.0, loop=True)
    for bar, root in enumerate(roots):
        backing(loop, name, root, bar * 8, 8, .7)
        melody(loop, s, name, bar * 8 + 1.6, bar * 8 + 5.6, .4)
    loop.save(f'{ROOT}/ambient/ambient_{name}.mp3', .55)
    print(name, 'xong')
