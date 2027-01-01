"""Efectos de sonido y ambientes de Veralta, sintetizados desde cero.

Uso: python3 tools/audio/make_sfx.py  (escribe assets/audio/sfx/ y assets/audio/ambience/)

No usa grabaciones: cada sonido se arma con ruido filtrado, osciladores y
envolventes. Cada variante usa su propia semilla, asi que los pasos no se
repiten iguales.
"""

from __future__ import annotations

import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import audiolib as al  # noqa: E402

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio")
SR = al.SR


def rng(seed: int) -> np.random.Generator:
    return np.random.default_rng(seed)


def n_of(seconds: float) -> int:
    return int(seconds * SR)


def out(kind: str, name: str, audio: np.ndarray, peak_db: float = -3.0, mono: bool = True, loudness: float | None = None) -> None:
    y = audio.astype(np.float32)
    if kind == "sfx":
        # Sin chasquidos al empezar ni al terminar.
        y = al.fade(y, 0.002, 0.02)
    if loudness is not None:
        y = al.match_loudness(y, loudness, peak_db)
    else:
        y = al.normalize(y, peak_db)
    al.write_ogg(os.path.join(ROOT, kind, name + ".ogg"), y, quality=5.0, mono=mono)


def room(x: np.ndarray, wet: float = 0.12, size: float = 0.5) -> np.ndarray:
    st = al.stereo(x)
    return al.reverb(st, room=size, damp=0.5, wet=wet).mean(axis=1)


# --- pasos ------------------------------------------------------------------------------

def step_grass(seed: int) -> np.ndarray:
    r = rng(seed)
    length = 0.22
    y = np.zeros(n_of(length), np.float32)
    # Pisada sorda y el crujido de las hojas (varios granitos).
    thump = al.lowpass(al.noise(0.06, r), 180) * al.exp_decay(n_of(0.06), 0.018)
    al.place(y, thump, 0.0, 1.2)
    for _ in range(r.integers(5, 9)):
        g = al.bandpass(al.noise(0.03, r), 1200, 6500) * al.exp_decay(n_of(0.03), 0.006)
        al.place(y, g, r.uniform(0.0, 0.09), r.uniform(0.25, 0.6))
    swish = al.bandpass(al.noise(length, r), 2000, 7000) * al.exp_decay(n_of(length), 0.05, 0.01)
    y += swish * 0.25
    return y


def step_stone(seed: int) -> np.ndarray:
    r = rng(seed)
    y = np.zeros(n_of(0.2), np.float32)
    thump = al.lowpass(al.noise(0.05, r), 320) * al.exp_decay(n_of(0.05), 0.012)
    tick = al.highpass(al.noise(0.02, r), 2500) * al.exp_decay(n_of(0.02), 0.003)
    scuff = al.bandpass(al.noise(0.1, r), 800, 3500) * al.exp_decay(n_of(0.1), 0.02, 0.01)
    al.place(y, thump, 0.0, 1.3)
    al.place(y, tick, 0.002, 0.7)
    al.place(y, scuff, 0.01, 0.2)
    return room(y, 0.15, 0.45)


def step_wood(seed: int) -> np.ndarray:
    r = rng(seed)
    length = 0.25
    t = al.t_axis(length)
    base = r.uniform(150, 210)
    y = np.zeros(len(t), np.float32)
    # Tabla hueca: modos de la madera que se apagan rapido.
    for ratio, amp, tau in [(1.0, 1.0, 0.05), (2.3, 0.5, 0.03), (3.9, 0.3, 0.02), (6.1, 0.15, 0.012)]:
        y += (np.sin(2 * np.pi * base * ratio * t) * amp * np.exp(-t / tau)).astype(np.float32)
    tick = al.bandpass(al.noise(0.02, r), 1500, 6000) * al.exp_decay(n_of(0.02), 0.004)
    al.place(y, tick, 0.0, 0.6)
    y[: n_of(0.002)] *= np.linspace(0, 1, n_of(0.002))
    return room(y, 0.1, 0.4)


def step_sand(seed: int) -> np.ndarray:
    r = rng(seed)
    length = 0.26
    n = n_of(length)
    grains = (r.random(n) < 0.08).astype(np.float32) * r.standard_normal(n).astype(np.float32)
    shh = al.bandpass(al.noise(length, r) * 0.5 + grains * 2.0, 1500, 7000)
    env = al.env_adsr(n, 0.02, 0.05, 0.5, 0.15)
    thump = al.lowpass(al.noise(0.05, r), 150) * al.exp_decay(n_of(0.05), 0.02)
    y = shh * env
    al.place(y, thump, 0.0, 0.8)
    return y


# --- movimiento ---------------------------------------------------------------------------

def jump(seed: int) -> np.ndarray:
    r = rng(seed)
    length = 0.3
    n = n_of(length)
    x = al.noise(length, r)
    # Barrido de la tela hacia arriba.
    out_y = np.zeros(n, np.float32)
    for i, (lo, hi) in enumerate([(300, 900), (600, 1600), (1000, 2600)]):
        seg = al.bandpass(x, lo, hi)
        w = np.exp(-((np.arange(n) / n - (0.2 + i * 0.15)) ** 2) / 0.02)
        out_y += seg * w.astype(np.float32)
    return out_y * al.env_adsr(n, 0.03, 0.1, 0.6, 0.12)


def land(seed: int, hard: bool) -> np.ndarray:
    r = rng(seed)
    length = 0.45 if hard else 0.3
    y = np.zeros(n_of(length), np.float32)
    thump = al.lowpass(al.noise(0.15, r), 140 if hard else 200) * al.exp_decay(n_of(0.15), 0.05 if hard else 0.03)
    al.place(y, thump, 0.0, 1.6 if hard else 1.0)
    al.place(y, step_grass(seed + 100), 0.0, 0.8)
    al.place(y, step_grass(seed + 101), 0.04, 0.6)
    if hard:
        cloth = jump(seed + 7)[::-1] * 0.4
        al.place(y, cloth, 0.02, 1.0)
    return y


def splash(seed: int) -> np.ndarray:
    r = rng(seed)
    length = 1.2
    n = n_of(length)
    body = al.lowpass(al.noise(length, r), 2500) * al.exp_decay(n, 0.18, 0.005)
    hiss = al.highpass(al.noise(length, r), 3000) * al.exp_decay(n, 0.08)
    y = body * 0.9 + hiss * 0.4
    for _ in range(14):
        f0 = r.uniform(400, 900)
        d = r.uniform(0.03, 0.08)
        b = al.sine_sweep(f0, f0 * r.uniform(1.6, 2.4), d) * al.exp_decay(n_of(d), d / 3)
        al.place(y, b, r.uniform(0.1, 0.9), r.uniform(0.1, 0.3))
    return y


def swim(seed: int) -> np.ndarray:
    r = rng(seed)
    length = 0.7
    n = n_of(length)
    x = al.bandpass(al.noise(length, r), 300, 2500)
    env = np.sin(np.linspace(0, np.pi, n)) ** 1.5
    y = x * env.astype(np.float32) * 0.8
    for _ in range(6):
        f0 = r.uniform(500, 1100)
        d = r.uniform(0.02, 0.06)
        b = al.sine_sweep(f0, f0 * 2.0, d) * al.exp_decay(n_of(d), d / 3)
        al.place(y, b, r.uniform(0.2, 0.6), 0.15)
    return y


def climb(seed: int) -> np.ndarray:
    r = rng(seed)
    y = np.zeros(n_of(0.25), np.float32)
    scrape = al.bandpass(al.noise(0.18, r), 900, 4500) * al.env_adsr(n_of(0.18), 0.01, 0.05, 0.4, 0.08)
    grit = (r.random(n_of(0.18)) < 0.05) * r.standard_normal(n_of(0.18))
    al.place(y, scrape + al.highpass(grit.astype(np.float32), 2000) * 0.5, 0.0, 0.7)
    al.place(y, al.lowpass(al.noise(0.05, r), 250) * al.exp_decay(n_of(0.05), 0.015), 0.0, 1.0)
    return y


# --- objetos -----------------------------------------------------------------------------

def bell(freq: float, length: float, amp: float = 1.0) -> np.ndarray:
    t = al.t_axis(length)
    y = np.zeros(len(t), np.float32)
    for ratio, a, tau in [(1.0, 1.0, 0.8), (2.0, 0.4, 0.5), (3.01, 0.25, 0.3), (4.2, 0.12, 0.2), (5.4, 0.08, 0.12)]:
        y += (np.sin(2 * np.pi * freq * ratio * t) * a * np.exp(-t / (tau * length))).astype(np.float32)
    y[: n_of(0.003)] *= np.linspace(0, 1, n_of(0.003))
    y[-n_of(0.05):] *= np.linspace(1, 0, n_of(0.05))
    return y * amp


def pickup(seed: int) -> np.ndarray:
    y = np.zeros(n_of(1.2), np.float32)
    for i, f in enumerate([1046.5, 1318.5, 1568.0, 2093.0]):
        al.place(y, bell(f, 0.9, 0.6 - i * 0.08), i * 0.06)
    shimmer = al.highpass(al.noise(1.2, rng(seed)), 6000) * al.exp_decay(n_of(1.2), 0.25) * 0.05
    return al.reverb(al.stereo(y + shimmer), 0.8, 0.4, 0.3).mean(axis=1)


def page(seed: int) -> np.ndarray:
    r = rng(seed)
    length = 0.9
    y = np.zeros(n_of(length), np.float32)
    # Papel: rafagas cortas de ruido agudo con intensidad irregular.
    for _ in range(18):
        d = r.uniform(0.01, 0.05)
        b = al.bandpass(al.noise(d, r), 2000, 9000) * al.env_adsr(n_of(d), 0.002, 0.01, 0.5, d * 0.5)
        al.place(y, b, r.uniform(0.0, 0.35), r.uniform(0.2, 0.7))
    al.place(y, bell(1568.0, 0.6, 0.25), 0.3)
    al.place(y, bell(2093.0, 0.6, 0.2), 0.38)
    return y


def lantern_refill(seed: int) -> np.ndarray:
    r = rng(seed)
    length = 1.3
    y = np.zeros(n_of(length), np.float32)
    # Glu glu del aceite.
    for k in range(5):
        f0 = r.uniform(140, 260)
        d = r.uniform(0.06, 0.1)
        g = al.sine_sweep(f0, f0 * 1.8, d) * al.env_adsr(n_of(d), 0.005, 0.02, 0.6, d * 0.5)
        al.place(y, g, 0.05 + k * 0.11, 0.6)
    # La llama que se aviva.
    n = n_of(0.8)
    flame = al.lowpass(al.noise(0.8, r), 900) * al.env_adsr(n, 0.25, 0.2, 0.6, 0.35)
    al.place(y, flame, 0.5, 0.9)
    al.place(y, bell(880.0, 0.7, 0.15), 0.7)
    return y


def lantern_out(seed: int) -> np.ndarray:
    r = rng(seed)
    length = 0.8
    n = n_of(length)
    fizz = al.highpass(al.noise(length, r), 2500) * al.exp_decay(n, 0.2)
    puff = al.lowpass(al.noise(0.2, r), 300) * al.exp_decay(n_of(0.2), 0.06)
    y = fizz * 0.5
    al.place(y, puff, 0.0, 1.0)
    return y


def door(seed: int, opening: bool) -> np.ndarray:
    r = rng(seed)
    length = 0.9 if opening else 0.5
    y = np.zeros(n_of(length), np.float32)
    if opening:
        # Chirrido de bisagra: tono aspero que cambia de altura.
        d = 0.6
        t = al.t_axis(d)
        f = 330 + 120 * np.sin(2 * np.pi * 1.3 * t) + r.uniform(-20, 20)
        phase = 2 * np.pi * np.cumsum(f) / SR
        saw = (2 * ((phase / (2 * np.pi)) % 1.0) - 1).astype(np.float32)
        am = (0.6 + 0.4 * (r.random(len(t)) < 0.3)).astype(np.float32)
        creak = al.bandpass(saw * am, 500, 3000) * al.env_adsr(len(t), 0.05, 0.1, 0.7, 0.2)
        al.place(y, creak, 0.12, 0.5)
        al.place(y, step_wood(seed + 3), 0.0, 0.5)
        al.place(y, al.highpass(al.noise(0.02, r), 3000) * al.exp_decay(n_of(0.02), 0.004), 0.0, 0.6)
    else:
        al.place(y, al.lowpass(al.noise(0.12, r), 260) * al.exp_decay(n_of(0.12), 0.04), 0.0, 1.3)
        al.place(y, step_wood(seed + 5), 0.0, 0.8)
        al.place(y, al.highpass(al.noise(0.02, r), 3000) * al.exp_decay(n_of(0.02), 0.004), 0.06, 0.7)
    return room(y, 0.2, 0.55)


def whistle(seed: int) -> np.ndarray:
    r = rng(seed)
    y = np.zeros(n_of(1.0), np.float32)
    for k, (f0, f1, d, at) in enumerate([(1320, 1760, 0.28, 0.0), (1760, 1480, 0.42, 0.34)]):
        t = al.t_axis(d)
        f = np.linspace(f0, f1, len(t)) * (1 + 0.012 * np.sin(2 * np.pi * 6 * t))
        tone = np.sin(2 * np.pi * np.cumsum(f) / SR).astype(np.float32)
        breath = al.bandpass(al.noise(d, r), 1200, 3000) * 0.05
        al.place(y, (tone + breath) * al.env_adsr(len(t), 0.03, 0.05, 0.85, 0.08), at, 0.7)
    return al.reverb(al.stereo(y), 0.7, 0.4, 0.2).mean(axis=1)


def shadow_hiss(seed: int) -> np.ndarray:
    r = rng(seed)
    length = 1.4
    n = n_of(length)
    t = al.t_axis(length)
    hiss = al.bandpass(al.noise(length, r), 2000, 6000) * (0.6 + 0.4 * np.sin(2 * np.pi * 9 * t)).astype(np.float32)
    growl = al.lowpass(al.noise(length, r), 120) * (0.5 + 0.5 * np.sin(2 * np.pi * 3 * t)).astype(np.float32)
    return (hiss * 0.6 + growl * 1.2) * al.env_adsr(n, 0.3, 0.3, 0.7, 0.5)


def shadow_vanish(seed: int) -> np.ndarray:
    r = rng(seed)
    length = 1.2
    n = n_of(length)
    swell = al.bandpass(al.noise(length, r), 400, 4000) * (np.linspace(0, 1, n) ** 2).astype(np.float32)
    y = swell[::-1] * 0.7
    down = al.sine_sweep(1400, 300, 0.7) * al.exp_decay(n_of(0.7), 0.25) * 0.3
    al.place(y, down, 0.05)
    for i in range(6):
        al.place(y, bell(2000 + i * 330, 0.4, 0.08), 0.05 + i * 0.05)
    return y


# --- interfaz ------------------------------------------------------------------------------

def ui_click(seed: int) -> np.ndarray:
    t = al.t_axis(0.08)
    y = (np.sin(2 * np.pi * 1100 * t) * np.exp(-t / 0.012) + np.sin(2 * np.pi * 2750 * t) * 0.3 * np.exp(-t / 0.006)).astype(np.float32)
    y += al.highpass(al.noise(0.08, rng(seed)), 3000) * np.exp(-t / 0.003).astype(np.float32) * 0.2
    return y


def ui_hover(seed: int) -> np.ndarray:
    t = al.t_axis(0.05)
    return (np.sin(2 * np.pi * 1800 * t) * np.exp(-t / 0.008)).astype(np.float32) * 0.6


def ui_swoosh(seed: int, up: bool) -> np.ndarray:
    r = rng(seed)
    length = 0.35
    n = n_of(length)
    x = al.noise(length, r)
    bands = [(400, 1200), (900, 2500), (1800, 5000)]
    if not up:
        bands = bands[::-1]
    y = np.zeros(n, np.float32)
    for i, (lo, hi) in enumerate(bands):
        w = np.exp(-((np.arange(n) / n - (0.25 + i * 0.2)) ** 2) / 0.015)
        y += al.bandpass(x, lo, hi) * w.astype(np.float32)
    y *= 0.5
    al.place(y, bell(1318.5 if up else 987.8, 0.4, 0.25), 0.18 if up else 0.05)
    return y


def ui_confirm(seed: int) -> np.ndarray:
    y = np.zeros(n_of(0.5), np.float32)
    al.place(y, pluck(784.0, 0.35, seed), 0.0, 0.8)
    al.place(y, pluck(1174.7, 0.4, seed + 1), 0.07, 0.8)
    return y


def pluck(freq: float, length: float, seed: int) -> np.ndarray:
    """Cuerda pulsada (Karplus-Strong)."""
    r = rng(seed)
    n = n_of(length)
    period = int(SR / freq)
    buf = r.uniform(-1, 1, period).astype(np.float32)
    out_y = np.zeros(n, np.float32)
    for i in range(n):
        out_y[i] = buf[i % period]
        buf[i % period] = 0.5 * (buf[i % period] + buf[(i + 1) % period]) * 0.996
    return out_y * al.exp_decay(n, length / 3)


def dialogue_blip(seed: int) -> np.ndarray:
    # Notas de una escala pentatonica, suaves, para cada linea de dialogo.
    scale = [523.3, 587.3, 659.3, 784.0, 880.0]
    f = scale[seed % len(scale)]
    return pluck(f, 0.18, seed) * 0.7


# --- ambientes ---------------------------------------------------------------------------

def amb_wind(seconds: float = 40.0) -> np.ndarray:
    r = rng(900)
    chans = []
    for side in range(2):
        x = al.pink(seconds + 2, r)
        t = al.t_axis(seconds + 2)
        gust = 0.55 + 0.3 * np.sin(2 * np.pi * t / 9.0 + side) + 0.15 * np.sin(2 * np.pi * t / 3.7 + side * 2)
        low = al.bandpass(x, 120, 700) * gust.astype(np.float32)
        whistle_band = al.bandpass(x, 900, 1800) * (gust ** 3).astype(np.float32) * 0.35
        chans.append(low + whistle_band)
    st = np.stack(chans, axis=1)
    return al.loop_noise(st, 2.0)


def amb_ocean(seconds: float = 48.0) -> np.ndarray:
    r = rng(901)
    total = seconds + 3
    n = n_of(total)
    st = np.zeros((n, 2), np.float32)
    base = np.stack([al.lowpass(al.brown(total, r), 500), al.lowpass(al.brown(total, r), 500)], axis=1) * 0.5
    st += base
    t = 0.0
    while t < total - 2:
        period = r.uniform(6.0, 9.0)
        d = period
        m = n_of(d)
        swell = al.lowpass(al.pink(d, r), 1200) * al.env_adsr(m, d * 0.45, d * 0.15, 0.5, d * 0.4)
        crash = al.highpass(al.pink(d, r), 1500) * al.env_adsr(m, d * 0.45, d * 0.1, 0.3, d * 0.4) * 0.6
        pan = r.uniform(-0.6, 0.6)
        wave_st = al.stereo(swell + crash, pan)
        i = n_of(t)
        j = min(n, i + m)
        st[i:j] += wave_st[: j - i]
        t += period * r.uniform(0.55, 0.75)
    return al.loop_noise(st, 3.0)


def bird_call(r: np.random.Generator) -> np.ndarray:
    kind = r.integers(0, 3)
    y = np.zeros(n_of(1.2), np.float32)
    if kind == 0:
        # Trino: notas cortas repetidas que bajan.
        f = r.uniform(3200, 4500)
        for k in range(r.integers(4, 9)):
            d = 0.05
            s = al.sine_sweep(f * 1.1, f * 0.9, d) * np.hanning(n_of(d)).astype(np.float32)
            al.place(y, s, k * 0.07, 0.5)
            f *= 0.97
    elif kind == 1:
        # Silbido de dos notas que sube.
        f = r.uniform(2200, 3000)
        for k, ratio in enumerate([1.0, 1.26]):
            d = 0.16
            s = al.sine_sweep(f * ratio, f * ratio * 1.08, d) * np.hanning(n_of(d)).astype(np.float32)
            al.place(y, s, k * 0.2, 0.5)
    else:
        # Gorjeo: barridos rapidos con modulacion.
        d = r.uniform(0.3, 0.6)
        t = al.t_axis(d)
        f = r.uniform(3000, 4200) + 700 * np.sin(2 * np.pi * r.uniform(14, 24) * t)
        s = np.sin(2 * np.pi * np.cumsum(f) / SR).astype(np.float32) * np.hanning(len(t)).astype(np.float32)
        al.place(y, s, 0.0, 0.4)
    return y


def amb_birds(seconds: float = 40.0) -> np.ndarray:
    r = rng(902)
    n = n_of(seconds)
    st = np.zeros((n, 2), np.float32)
    leaves = np.stack([al.bandpass(al.pink(seconds, r), 1500, 6000), al.bandpass(al.pink(seconds, r), 1500, 6000)], axis=1) * 0.04
    st += leaves
    t = 0.3
    while t < seconds - 1.5:
        call = bird_call(r)
        pan = r.uniform(-0.9, 0.9)
        gain = r.uniform(0.15, 0.55)
        i = n_of(t)
        j = min(n, i + len(call))
        st[i:j] += al.stereo(call, pan)[: j - i] * gain
        t += r.uniform(0.6, 2.8)
    st = al.reverb(st, 0.75, 0.5, 0.25)
    return al.loop_noise(st, 1.0)


def amb_crickets(seconds: float = 30.0) -> np.ndarray:
    r = rng(903)
    n = n_of(seconds)
    t = al.t_axis(seconds)
    st = np.zeros((n, 2), np.float32)
    for k in range(5):
        carrier = r.uniform(3800, 5200)
        rate = r.uniform(25, 40)
        chirp_period = r.uniform(0.6, 1.1)
        pulses = (np.sin(2 * np.pi * rate * t) > 0.3).astype(np.float32)
        chirps = ((t % chirp_period) < chirp_period * 0.35).astype(np.float32)
        smooth = al.lowpass(pulses * chirps, 200)
        tone = np.sin(2 * np.pi * carrier * t).astype(np.float32) * smooth
        st += al.stereo(tone, r.uniform(-0.9, 0.9)) * r.uniform(0.08, 0.2)
    # Un rumor grave y bajo de la noche.
    st += np.stack([al.lowpass(al.pink(seconds, r), 300), al.lowpass(al.pink(seconds, r), 300)], axis=1) * 0.08
    return al.loop_noise(st, 1.0)


def amb_fountain(seconds: float = 20.0) -> np.ndarray:
    r = rng(904)
    n = n_of(seconds)
    y = al.bandpass(al.pink(seconds, r), 400, 5000) * 0.35
    for _ in range(int(seconds * 35)):
        f0 = r.uniform(600, 2000)
        d = r.uniform(0.01, 0.04)
        b = al.sine_sweep(f0, f0 * r.uniform(1.3, 2.0), d) * al.exp_decay(n_of(d), d / 3)
        al.place(y, b, r.uniform(0, seconds - 0.05), r.uniform(0.03, 0.12))
    return al.loop_noise(y, 1.0)


def amb_waterfall(seconds: float = 20.0) -> np.ndarray:
    r = rng(905)
    y = al.lowpass(al.pink(seconds, r), 2500) * 0.6 + al.lowpass(al.brown(seconds, r), 400) * 0.6
    return al.loop_noise(y, 1.0)


def amb_fire(seconds: float = 20.0) -> np.ndarray:
    r = rng(906)
    n = n_of(seconds)
    y = al.lowpass(al.brown(seconds, r), 250) * 0.6
    y += al.bandpass(al.pink(seconds, r), 1500, 5000) * 0.03
    for _ in range(int(seconds * 14)):
        d = r.uniform(0.004, 0.02)
        pop = al.bandpass(al.noise(d, r), r.uniform(800, 2000), 7000) * al.exp_decay(n_of(d), d / 4)
        al.place(y, pop, r.uniform(0, seconds - 0.05), r.uniform(0.2, 0.9))
    return al.loop_noise(y, 1.0)


def amb_windmill(seconds: float = 10.47) -> np.ndarray:
    # Una vuelta de las aspas: dos crujidos de madera y el roce del eje.
    r = rng(907)
    n = n_of(seconds)
    y = al.lowpass(al.pink(seconds, r), 400) * 0.08
    for at in [0.4, seconds / 2 + 0.4]:
        d = 0.9
        t = al.t_axis(d)
        f = 180 + 60 * np.sin(2 * np.pi * 0.8 * t)
        phase = 2 * np.pi * np.cumsum(f) / SR
        saw = (2 * ((phase / (2 * np.pi)) % 1.0) - 1).astype(np.float32)
        creak = al.bandpass(saw * (0.5 + 0.5 * (r.random(len(t)) < 0.2)), 300, 2000) * al.env_adsr(len(t), 0.2, 0.2, 0.6, 0.3)
        al.place(y, creak, at, 0.35)
    return y


def main() -> None:
    sfx = {}
    for i in range(4):
        sfx[f"step_grass_{i}"] = step_grass(10 + i)
        sfx[f"step_stone_{i}"] = step_stone(20 + i)
        sfx[f"step_wood_{i}"] = step_wood(30 + i)
        sfx[f"step_sand_{i}"] = step_sand(40 + i)
    for i in range(3):
        sfx[f"swim_{i}"] = swim(50 + i)
        sfx[f"climb_{i}"] = climb(60 + i)
    sfx.update({
        "jump": jump(70), "land_soft": land(71, False), "land_hard": land(72, True),
        "splash": splash(73), "pickup": pickup(74), "page": page(75),
        "lantern_refill": lantern_refill(76), "lantern_out": lantern_out(77),
        "door_open": door(78, True), "door_close": door(79, False),
        "whistle": whistle(80), "shadow_hiss": shadow_hiss(81), "shadow_vanish": shadow_vanish(82),
        "ui_click": ui_click(83), "ui_hover": ui_hover(84), "ui_open": ui_swoosh(85, True),
        "ui_close": ui_swoosh(86, False), "ui_confirm": ui_confirm(87),
    })
    for i in range(5):
        sfx[f"blip_{i}"] = dialogue_blip(i)
    quiet = {"ui_hover": -9.0, "ui_click": -6.0}
    for name, audio in sfx.items():
        out("sfx", name, audio, quiet.get(name.split("_0")[0], -3.0))
    ambience = {
        "wind": (amb_wind(), False, -24.0), "ocean": (amb_ocean(), False, -22.0),
        "birds": (amb_birds(), False, -26.0), "crickets": (amb_crickets(), False, -27.0),
        "fountain": (amb_fountain(), True, -20.0), "waterfall": (amb_waterfall(), True, -18.0),
        "fire": (amb_fire(), True, -20.0), "windmill": (amb_windmill(), True, -24.0),
    }
    for name, (audio, mono, loud) in ambience.items():
        out("ambience", name, audio, -2.0, mono=mono, loudness=loud)
    print(f"{len(sfx)} efectos y {len(ambience)} ambientes")


if __name__ == "__main__":
    main()
