"""Utilidades para generar el audio de Veralta sin archivos externos.

- Render de partituras (notas MIDI) con una SoundFont General MIDI por medio
  de tinysoundfont, fuera de tiempo real.
- Reverberacion tipo Freeverb, compresion suave, normalizacion y fundidos.
- Loops sin corte: la cola de la reverberacion se suma al principio.
- Exportacion a OGG Vorbis con ffmpeg.

Todo es determinista: la misma version del script da los mismos archivos.
"""

from __future__ import annotations

import os
import subprocess
import tempfile
import wave

import numpy as np
from scipy import signal

SR = 44100
SOUNDFONT = os.environ.get("VERALTA_SF2", "/usr/share/sounds/sf2/TimGM6mb.sf2")


# --- partituras ------------------------------------------------------------------------

class Score:
    """Notas en pulsos (beats) sobre canales con su instrumento General MIDI."""

    def __init__(self, bpm: float, beats_per_bar: int = 4):
        self.bpm = bpm
        self.bpb = beats_per_bar
        self.channels: dict[int, int] = {}
        self.volumes: dict[int, int] = {}
        self.pans: dict[int, int] = {}
        self.notes: list[tuple[float, float, int, int, int]] = []

    def instrument(self, channel: int, program: int, volume: int = 100, pan: int = 64) -> None:
        self.channels[channel] = program
        self.volumes[channel] = volume
        self.pans[channel] = pan

    def note(self, channel: int, start: float, dur: float, pitch: int, vel: int = 80) -> None:
        self.notes.append((start, dur, channel, pitch, vel))

    def seconds(self, beats: float) -> float:
        return beats * 60.0 / self.bpm

    def length_beats(self) -> float:
        return max((s + d for s, d, *_ in self.notes), default=0.0)


def render(score: Score, tail: float = 4.0, gain_db: float = -6.0) -> np.ndarray:
    """Devuelve audio estereo float32 (n, 2) a SR."""
    import tinysoundfont

    synth = tinysoundfont.Synth(gain=gain_db, samplerate=SR)
    sfid = synth.sfload(SOUNDFONT)
    for ch, prog in score.channels.items():
        if ch == 9:
            synth.program_select(ch, sfid, 128, 0)
        else:
            synth.program_select(ch, sfid, 0, prog)
        synth.control_change(ch, 7, score.volumes.get(ch, 100))
        synth.control_change(ch, 10, score.pans.get(ch, 64))
    events: list[tuple[float, int, int, int, int]] = []
    for start, dur, ch, pitch, vel in score.notes:
        t0 = score.seconds(start)
        t1 = score.seconds(start + dur)
        events.append((t0, 1, ch, pitch, vel))
        events.append((t1 - 0.005, 0, ch, pitch, 0))
    events.sort(key=lambda e: (e[0], e[1]))
    total = score.seconds(score.length_beats()) + tail
    n_total = int(total * SR)
    out = np.zeros((n_total, 2), dtype=np.float32)
    pos = 0
    for t, kind, ch, pitch, vel in events + [(total, -1, 0, 0, 0)]:
        target = min(int(t * SR), n_total)
        if target > pos:
            buf = synth.generate(target - pos)
            block = np.frombuffer(buf, dtype=np.float32).reshape(-1, 2)
            out[pos:target] = block
            pos = target
        if kind == 1:
            synth.noteon(ch, pitch, vel)
        elif kind == 0:
            synth.noteoff(ch, pitch)
    return out


# --- efectos -------------------------------------------------------------------------

def _allpass(x: np.ndarray, delay: int, g: float = 0.5) -> np.ndarray:
    b = np.zeros(delay + 1)
    a = np.zeros(delay + 1)
    b[0] = -g
    b[-1] = 1.0
    a[0] = 1.0
    a[-1] = -g
    return signal.lfilter(b, a, x)


def reverb(audio: np.ndarray, room: float = 0.82, damp: float = 0.35, wet: float = 0.28, width: float = 1.0, predelay: float = 0.02) -> np.ndarray:
    """Reverberacion tipo Freeverb (peines en paralelo y pasatodos en serie)."""
    combs = [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617]
    allpasses = [556, 441, 341, 225]
    spread = 23
    mono = audio.mean(axis=1).astype(np.float64) * 0.35
    pd = int(predelay * SR)
    mono = np.concatenate([np.zeros(pd), mono])[: len(mono)]
    outs = []
    for side in (0, spread):
        acc = np.zeros(len(mono))
        for d in combs:
            acc += _comb_fast(mono, d + side, room, damp)
        for d in allpasses:
            acc = _allpass(acc, d + side)
        outs.append(acc)
    wet_l = outs[0] * (0.5 + width / 2) + outs[1] * (0.5 - width / 2)
    wet_r = outs[1] * (0.5 + width / 2) + outs[0] * (0.5 - width / 2)
    wet_st = np.stack([wet_l, wet_r], axis=1)
    return (audio * (1.0 - wet * 0.5) + wet_st * wet).astype(np.float32)


def _comb_fast(x: np.ndarray, delay: int, feedback: float, damp: float) -> np.ndarray:
    # y[n] = x[n-d] + f*((1-damp)*y[n-d] + damp*lp[n-1]) aproximado con un
    # peine IIR seguido de un pasabajos de un polo (vectorizado con lfilter).
    a = np.zeros(delay + 1)
    a[0] = 1.0
    a[-1] = -feedback
    b = np.zeros(delay + 1)
    b[-1] = 1.0
    y = signal.lfilter(b, a, x)
    return signal.lfilter([1.0 - damp], [1.0, -damp], y)


def lowpass(x: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    sos = signal.butter(order, cutoff, "low", fs=SR, output="sos")
    return signal.sosfilt(sos, x, axis=0).astype(np.float32)


def highpass(x: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    sos = signal.butter(order, cutoff, "high", fs=SR, output="sos")
    return signal.sosfilt(sos, x, axis=0).astype(np.float32)


def bandpass(x: np.ndarray, lo: float, hi: float, order: int = 2) -> np.ndarray:
    sos = signal.butter(order, [lo, hi], "band", fs=SR, output="sos")
    return signal.sosfilt(sos, x, axis=0).astype(np.float32)


def soft_clip(x: np.ndarray, drive: float = 1.0) -> np.ndarray:
    return (np.tanh(x * drive) / np.tanh(drive)).astype(np.float32)


def normalize(x: np.ndarray, peak_db: float = -1.0) -> np.ndarray:
    peak = float(np.max(np.abs(x))) or 1.0
    return (x / peak * 10 ** (peak_db / 20)).astype(np.float32)


def rms_db(x: np.ndarray) -> float:
    return 20 * np.log10(float(np.sqrt(np.mean(x.astype(np.float64) ** 2))) + 1e-12)


def match_loudness(x: np.ndarray, target_db: float, peak_db: float = -1.0) -> np.ndarray:
    """Lleva el RMS al valor pedido sin pasar del pico (con recorte suave)."""
    y = x * 10 ** ((target_db - rms_db(x)) / 20)
    peak = float(np.max(np.abs(y)))
    limit = 10 ** (peak_db / 20)
    if peak > limit:
        y = soft_clip(y / limit * 0.9, 1.2) * limit
    return y.astype(np.float32)


def fade(x: np.ndarray, fade_in: float = 0.0, fade_out: float = 0.0) -> np.ndarray:
    y = x.copy()
    n_in = int(fade_in * SR)
    n_out = int(fade_out * SR)
    if n_in:
        y[:n_in] *= np.linspace(0, 1, n_in)[:, None] if y.ndim == 2 else np.linspace(0, 1, n_in)
    if n_out:
        y[-n_out:] *= np.linspace(1, 0, n_out)[:, None] if y.ndim == 2 else np.linspace(1, 0, n_out)
    return y


def make_loop(x: np.ndarray, loop_seconds: float) -> np.ndarray:
    """Corta en loop_seconds y suma la cola (reverberacion) al principio."""
    n = int(loop_seconds * SR)
    body = x[:n].copy()
    tail = x[n:]
    k = min(len(tail), n)
    body[:k] += tail[:k]
    return body


def loop_noise(x: np.ndarray, crossfade: float = 1.0) -> np.ndarray:
    """Vuelve ciclico un sonido continuo (ruido, ambiente) con un fundido cruzado."""
    n = int(crossfade * SR)
    head = x[:n]
    body = x[n:].copy()
    ramp = np.linspace(0, 1, n)
    if x.ndim == 2:
        ramp = ramp[:, None]
    body[-n:] = body[-n:] * (1 - ramp) + head * ramp
    return body


def stereo(x: np.ndarray, pan: float = 0.0) -> np.ndarray:
    if x.ndim == 2:
        return x
    l = np.cos((pan + 1) * np.pi / 4)
    r = np.sin((pan + 1) * np.pi / 4)
    return np.stack([x * l * 1.414, x * r * 1.414], axis=1).astype(np.float32)


def write_ogg(path: str, audio: np.ndarray, quality: float = 6.0, mono: bool = False) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = audio
    if mono and data.ndim == 2:
        data = data.mean(axis=1)
    channels = 1 if data.ndim == 1 else 2
    pcm = np.clip(data, -1.0, 1.0)
    pcm = (pcm * 32767).astype(np.int16)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        tmp_path = tmp.name
    with wave.open(tmp_path, "wb") as w:
        w.setnchannels(channels)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp_path, "-c:a", "libvorbis", "-q:a", str(quality), "-map_metadata", "-1", "-fflags", "+bitexact", path], check=True)
    os.remove(tmp_path)


# --- sintesis para efectos ---------------------------------------------------------------

def t_axis(seconds: float) -> np.ndarray:
    return np.arange(int(seconds * SR)) / SR


def noise(seconds: float, rng: np.random.Generator) -> np.ndarray:
    return rng.standard_normal(int(seconds * SR)).astype(np.float32)


def pink(seconds: float, rng: np.random.Generator) -> np.ndarray:
    n = int(seconds * SR)
    white = rng.standard_normal(n)
    # Filtro de Paul Kellet (aproximacion de ruido rosa).
    b = [0.049922035, -0.095993537, 0.050612699, -0.004408786]
    a = [1, -2.494956002, 2.017265875, -0.522189400]
    return (signal.lfilter(b, a, white) * 4.0).astype(np.float32)


def brown(seconds: float, rng: np.random.Generator) -> np.ndarray:
    n = int(seconds * SR)
    x = np.cumsum(rng.standard_normal(n)) * 0.02
    x = signal.lfilter([1, -1], [1, -0.995], x)
    return (x / (np.max(np.abs(x)) + 1e-9)).astype(np.float32)


def env_adsr(n: int, a: float, d: float, s: float, r: float) -> np.ndarray:
    """Envolvente en segundos (a, d, r) con sustain s; dura n muestras."""
    na, nd, nr = int(a * SR), int(d * SR), int(r * SR)
    ns = max(n - na - nd - nr, 0)
    e = np.concatenate([
        np.linspace(0, 1, max(na, 1)),
        np.linspace(1, s, max(nd, 1)),
        np.full(ns, s),
        np.linspace(s, 0, max(nr, 1)),
    ])
    if len(e) < n:
        e = np.concatenate([e, np.zeros(n - len(e))])
    return e[:n].astype(np.float32)


def exp_decay(n: int, tau: float, attack: float = 0.002) -> np.ndarray:
    t = np.arange(n) / SR
    e = np.exp(-t / tau)
    na = max(int(attack * SR), 1)
    e[:na] *= np.linspace(0, 1, na)
    return e.astype(np.float32)


def sine_sweep(f0: float, f1: float, seconds: float, curve: str = "exp") -> np.ndarray:
    t = t_axis(seconds)
    if curve == "exp":
        f = f0 * (f1 / f0) ** (t / seconds)
    else:
        f = f0 + (f1 - f0) * t / seconds
    phase = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(phase).astype(np.float32)


def place(dst: np.ndarray, src: np.ndarray, at: float, gain: float = 1.0) -> None:
    i = int(at * SR)
    if i >= len(dst):
        return
    j = min(len(dst), i + len(src))
    dst[i:j] += src[: j - i] * gain
