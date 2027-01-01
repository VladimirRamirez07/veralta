"""Musica original de Veralta, compuesta aca nota por nota.

Uso: python3 tools/audio/compose_music.py  (escribe assets/audio/music/*.ogg)

Temas:
- menu: el tema principal (re mayor), arpa, cuerdas y flauta.
- day: la isla de dia (sol mayor), guitarra, pizzicato y ocarina.
- night: la noche con bruma (mi menor), caja de musica y cuerdas lentas.
- interior: adentro de las casas (fa mayor), piano y chelo.
Remates cortos: descubrir una zona, completar una mision, encender un
mirador y dormir.
"""

from __future__ import annotations

import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import audiolib as al  # noqa: E402

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio", "music")
NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}

# Instrumentos General MIDI.
PIANO, CELESTA, GLOCK, MUSICBOX = 0, 8, 9, 10
NYLON, STEEL, ACBASS = 24, 25, 32
VIOLIN, CELLO, PIZZ, HARP, STRINGS, SLOW_STRINGS, CHOIR = 40, 42, 45, 46, 48, 49, 52
HORN, OBOE, CLARINET, FLUTE, OCARINA, WARM_PAD = 60, 68, 71, 73, 79, 89


def midi(name: str) -> int:
    """'F#5' -> 78."""
    letter = name[0]
    rest = name[1:]
    acc = 0
    while rest and rest[0] in "#b":
        acc += 1 if rest[0] == "#" else -1
        rest = rest[1:]
    return 12 * (int(rest) + 1) + NAMES[letter] + acc


# Acordes: raiz y tipo.
QUALITY = {"": [0, 4, 7], "m": [0, 3, 7], "7": [0, 4, 7, 10], "maj7": [0, 4, 7, 11], "m7": [0, 3, 7, 10], "add9": [0, 4, 7, 14], "sus4": [0, 5, 7], "madd9": [0, 3, 7, 14]}


def chord(symbol: str) -> tuple[int, list[int], int | None]:
    """'A/C#' -> (raiz pc, intervalos, bajo pc)."""
    bass = None
    if "/" in symbol:
        symbol, b = symbol.split("/")
        bass = midi(b + "0") % 12
    root = symbol[0]
    i = 1
    if len(symbol) > 1 and symbol[1] in "#b":
        i = 2
    root_pc = midi(symbol[:i] + "0") % 12
    return root_pc, QUALITY[symbol[i:]], bass


def voicing(symbol: str, low: int, count: int = 4) -> list[int]:
    """Notas del acorde desde la nota low hacia arriba."""
    root, ints, _ = chord(symbol)
    pcs = [(root + x) % 12 for x in ints]
    out: list[int] = []
    n = low
    while len(out) < count:
        if n % 12 in pcs:
            out.append(n)
        n += 1
    return out


def bass_note(symbol: str, low: int = 36) -> int:
    root, _, bass = chord(symbol)
    pc = bass if bass is not None else root
    n = low
    while n % 12 != pc:
        n += 1
    return n


class Arranger:
    def __init__(self, score: al.Score, seed: int):
        self.s = score
        self.rng = np.random.default_rng(seed)

    def _jit(self) -> float:
        # Humanizar: pequenos corrimientos de tiempo (en pulsos).
        return float(self.rng.normal(0, 0.012))

    def _vel(self, v: int, spread: int = 6) -> int:
        return int(np.clip(v + self.rng.integers(-spread, spread + 1), 20, 127))

    def melody(self, ch: int, start: float, phrase: list[tuple[str | None, float]], vel: int = 84, legato: float = 0.95, shift: int = 0) -> float:
        t = start
        for name, dur in phrase:
            if name is not None:
                self.s.note(ch, max(t + self._jit(), 0), dur * legato, midi(name) + shift, self._vel(vel))
            t += dur
        return t

    def pad(self, ch: int, bar: int, symbol: str, low: int, count: int = 4, vel: int = 60, beats: float | None = None) -> None:
        b = beats if beats is not None else self.s.bpb
        for n in voicing(symbol, low, count):
            self.s.note(ch, bar * self.s.bpb, b, n, self._vel(vel, 3))

    def arp(self, ch: int, bar: int, symbol: str, low: int, pattern: list[int], step: float = 0.5, vel: int = 70, length: float | None = None) -> None:
        notes = voicing(symbol, low, max(pattern) + 1)
        t = bar * self.s.bpb
        for i, idx in enumerate(pattern):
            accent = 8 if i % 4 == 0 else 0
            self.s.note(ch, t + i * step + self._jit(), length or step * 1.8, notes[idx], self._vel(vel + accent))

    def bass(self, ch: int, bar: int, symbol: str, pattern: list[tuple[float, float, int]], low: int = 36, vel: int = 78) -> None:
        """pattern: (pulso, duracion, intervalo en semitonos sobre el bajo)."""
        root = bass_note(symbol, low)
        for beat, dur, iv in pattern:
            self.s.note(ch, bar * self.s.bpb + beat + self._jit(), dur, root + iv, self._vel(vel))

    def strum(self, ch: int, bar: int, symbol: str, low: int, rhythm: list[tuple[float, float, int]], spread: float = 0.025) -> None:
        """Rasgueo: cada golpe toca el acorde con las notas un poquito corridas."""
        notes = voicing(symbol, low, 5)
        for beat, dur, vel in rhythm:
            down = self.rng.random() < 0.7
            order = notes if down else notes[::-1]
            for i, n in enumerate(order):
                self.s.note(ch, bar * self.s.bpb + beat + i * spread + self._jit(), dur, n, self._vel(vel - i * 2))


def finish(audio: np.ndarray, loop_seconds: float | None, loudness: float, reverb_wet: float = 0.3, room: float = 0.84) -> np.ndarray:
    y = al.reverb(audio, room=room, wet=reverb_wet)
    y = al.highpass(y, 35)
    if loop_seconds:
        y = al.make_loop(y, loop_seconds)
    else:
        y = al.fade(y, 0.0, 0.6)
    return al.match_loudness(y, loudness)


# --- tema principal (menu) -------------------------------------------------------------

def theme_menu() -> np.ndarray:
    s = al.Score(76)
    s.instrument(0, FLUTE, 96, 70)
    s.instrument(1, HARP, 92, 50)
    s.instrument(2, STRINGS, 70, 64)
    s.instrument(3, CELLO, 80, 72)
    s.instrument(4, OBOE, 88, 58)
    a = Arranger(s, 11)
    A = ["D", "A/C#", "Bm", "G", "D", "A", "G", "A"]
    B = ["Em", "G", "D", "A", "Bm", "G", "Em", "A"]
    form = A + B + A
    for bar, c in enumerate(form):
        a.arp(1, bar, c, 50, [0, 1, 2, 3, 4, 3, 2, 1], 0.5, 66)
        a.pad(2, bar, c, 57, 4, 50)
        a.bass(3, bar, c, [(0, 2.0, 0), (2, 2.0, 7)], 38, 70)
    mel_a = [("F#5", 1), ("A5", 1), ("D6", 2), ("C#6", 1), ("B5", .5), ("A5", .5), ("A5", 2),
             ("B5", 1), ("A5", 1), ("F#5", 2), ("G5", 1), ("A5", 1), ("B5", 1), ("D6", 1),
             ("A5", 3), ("F#5", 1), ("E5", 1), ("F#5", 1), ("A5", 2),
             ("B5", 1), ("A5", 1), ("G5", 1), ("F#5", 1), ("E5", 4)]
    mel_b = [("G5", 1), ("F#5", 1), ("E5", 2), ("D5", 1), ("E5", 1), ("G5", 2),
             ("F#5", 1), ("A5", 1), ("D6", 1), ("C#6", .5), ("B5", .5), ("A5", 4),
             ("B5", 1), ("C#6", 1), ("D6", 2), ("B5", 1), ("D6", 1), ("G6", 1), ("F#6", 1),
             ("E6", 1), ("D6", 1), ("B5", 1), ("G5", 1), ("A5", 2), ("C#6", 2)]
    mel_end = mel_a[:-1] + [("D5", 4)]
    a.melody(0, 0, mel_a, 82)
    a.melody(4, 32, mel_b, 80, shift=-12)
    a.melody(0, 32, mel_b, 62)
    a.melody(0, 64, mel_end, 84)
    # Contracanto de chelo en la repeticion.
    a.melody(3, 64, [("D4", 4), ("C#4", 4), ("B3", 4), ("G3", 4), ("A3", 4), ("C#4", 4), ("B3", 4), ("A3", 4)], 58)
    audio = al.render(s, tail=5.0)
    return finish(audio, s.seconds(len(form) * 4), -19.0, 0.34)


# --- de dia ----------------------------------------------------------------------------

def theme_day() -> np.ndarray:
    s = al.Score(100)
    s.instrument(0, OCARINA, 92, 60)
    s.instrument(1, NYLON, 96, 46)
    s.instrument(2, PIZZ, 80, 80)
    s.instrument(3, ACBASS, 88, 64)
    s.instrument(4, VIOLIN, 80, 70)
    s.instrument(5, FLUTE, 78, 52)
    s.instrument(9, 0, 50, 64)
    a = Arranger(s, 22)
    A = ["G", "D/F#", "Em", "C", "G", "D", "C", "D"]
    B = ["C", "D", "Bm", "Em", "C", "D", "G", "G"]
    form = A + B + A + B
    rhythm = [(0, 0.9, 74), (1, 0.45, 58), (1.5, 0.9, 66), (2.5, 0.45, 60), (3, 0.9, 68)]
    for bar, c in enumerate(form):
        a.strum(1, bar, c, 52, rhythm)
        a.bass(3, bar, c, [(0, 1.4, 0), (1.5, 0.5, 7), (2, 1.4, 12), (3.5, 0.5, 7)], 36, 74)
        if bar >= 16:
            a.arp(2, bar, c, 67, [0, 2, 1, 2], 1.0, 58, 0.4)
        # Maracas suaves en las corcheas.
        for i in range(8):
            s.note(9, bar * 4 + i * 0.5, 0.2, 70, 38 if i % 2 else 52)
    mel_a = [("D5", .5), ("E5", .5), ("G5", 1), ("G5", 1), ("A5", 1),
             ("F#5", 1.5), ("E5", .5), ("D5", 2),
             ("E5", 1), ("G5", 1), ("B5", 1), ("A5", 1),
             ("G5", 2), ("E5", 2),
             ("D5", .5), ("E5", .5), ("G5", 1), ("B5", 1), ("D6", 1),
             ("C6", 1), ("B5", 1), ("A5", 2),
             ("G5", 1), ("E5", 1), ("A5", 1), ("G5", 1),
             ("F#5", 4)]
    mel_b = [("E5", 1), ("G5", 1), ("C6", 2),
             ("D6", 1), ("C6", 1), ("A5", 2),
             ("B5", 1), ("A5", 1), ("F#5", 1), ("D5", 1),
             ("E5", 3), ("G5", 1),
             ("C6", 1), ("B5", 1), ("A5", 1), ("G5", 1),
             ("A5", 1), ("B5", 1), ("C6", 1), ("A5", 1),
             ("B5", 2), ("G5", 2),
             ("G5", 4)]
    a.melody(0, 0, mel_a, 84)
    a.melody(0, 32, mel_b, 82)
    a.melody(4, 64, mel_a, 76)
    a.melody(5, 64, mel_a, 56, shift=12)
    a.melody(4, 96, mel_b, 78)
    a.melody(0, 96, mel_b, 60, shift=-12)
    audio = al.render(s, tail=4.0)
    return finish(audio, s.seconds(len(form) * 4), -20.0, 0.24, 0.78)


# --- de noche --------------------------------------------------------------------------

def theme_night() -> np.ndarray:
    s = al.Score(64)
    s.instrument(0, MUSICBOX, 88, 56)
    s.instrument(1, SLOW_STRINGS, 74, 64)
    s.instrument(2, FLUTE, 72, 74)
    s.instrument(3, CELLO, 70, 64)
    s.instrument(4, CELESTA, 64, 44)
    a = Arranger(s, 33)
    prog = ["Em", "Cmaj7", "Am", "B7", "Em", "C", "D", "B7"]
    form = prog + prog
    for bar, c in enumerate(form):
        a.pad(1, bar, c, 52, 4, 46)
        a.bass(3, bar, c, [(0, 4.0, 0)], 36, 60)
        a.arp(4, bar, c, 64, [0, 2, 1, 3], 1.0, 44, 1.8)
    mel = [("B5", 1.5), ("A5", .5), ("G5", 2),
           ("E5", 1), ("G5", 1), ("B5", 2),
           ("C6", 1), ("B5", 1), ("A5", 2),
           ("F#5", 2), ("D#5", 2),
           ("E5", 1), ("G5", 1), ("B5", 1), ("E6", 1),
           ("D6", 3), ("C6", 1),
           ("B5", 1), ("A5", 1), ("F#5", 2),
           ("D#5", 4)]
    a.melody(0, 0, mel, 74)
    flute = [(None, 1), ("E5", 1), ("G5", 1), ("B4", 1),
             ("C5", 3), ("B4", 1),
             ("A4", 2), ("C5", 2),
             ("B4", 4),
             ("G4", 1), ("B4", 1), ("E5", 2),
             ("E5", 2), ("G5", 2),
             ("F#5", 2), ("A4", 2),
             ("B4", 4)]
    a.melody(2, 32, flute, 66)
    a.melody(0, 32, mel, 48, shift=12)
    audio = al.render(s, tail=6.0)
    return finish(audio, s.seconds(len(form) * 4), -22.0, 0.42, 0.9)


# --- adentro ---------------------------------------------------------------------------

def theme_interior() -> np.ndarray:
    s = al.Score(76)
    s.instrument(0, PIANO, 96, 58)
    s.instrument(1, PIANO, 80, 64)
    s.instrument(2, CELLO, 76, 74)
    s.instrument(3, NYLON, 70, 44)
    a = Arranger(s, 44)
    A = ["F", "Dm", "Bb", "C", "F", "Am", "Bb", "C"]
    B = ["Dm", "Bb", "F", "C", "Dm", "Bb", "C", "F"]
    form = A + B
    for bar, c in enumerate(form):
        a.arp(1, bar, c, 41, [0, 2, 1, 2, 3, 2, 1, 2], 0.5, 52)
        root = bass_note(c, 36)
        s.note(2, bar * 4, 3.8, root, 62)
        if bar >= 8:
            a.arp(3, bar, c, 55, [0, 1, 2, 1], 1.0, 46, 0.9)
    mel_a = [("A4", 1), ("C5", 1), ("F5", 2), ("E5", 1), ("D5", 1), ("A4", 2),
             ("D5", 1), ("F5", 1), ("Bb5", 1), ("A5", 1), ("G5", 4),
             ("A5", 1), ("G5", 1), ("F5", 1), ("C5", 1), ("E5", 2), ("C5", 2),
             ("D5", 1), ("F5", 1), ("E5", 1), ("D5", 1), ("C5", 2), ("E5", 1), ("G5", 1)]
    mel_b = [("F5", 1.5), ("E5", .5), ("D5", 2), ("D5", 1), ("F5", 1), ("Bb5", 2),
             ("A5", 1), ("C6", 1), ("A5", 1), ("F5", 1), ("G5", 4),
             ("A5", 1), ("F5", 1), ("D5", 2), ("Bb5", 1), ("A5", 1), ("G5", 1), ("F5", 1),
             ("E5", 2), ("G5", 2), ("F5", 4)]
    a.melody(0, 0, mel_a, 76)
    a.melody(0, 32, mel_b, 74)
    audio = al.render(s, tail=5.0)
    return finish(audio, s.seconds(len(form) * 4), -22.0, 0.3, 0.8)


# --- remates -------------------------------------------------------------------------

def sting_discovery() -> np.ndarray:
    s = al.Score(70)
    s.instrument(0, HARP, 100)
    s.instrument(1, STRINGS, 90)
    s.instrument(2, GLOCK, 70)
    s.instrument(3, FLUTE, 86)
    a = Arranger(s, 55)
    # Glissando de arpa hacia arriba y acorde que se abre.
    notes = voicing("Dadd9", 50, 12)
    for i, n in enumerate(notes):
        s.note(0, i * 0.12, 2.5, n, 70 + i)
    for n in voicing("Dadd9", 50, 5):
        s.note(1, 0.8, 4.5, n, 74)
    a.melody(3, 1.2, [("A5", 1), ("D6", 1), ("E6", 2.5)], 84)
    for i, n in enumerate([86, 90, 93, 98]):
        s.note(2, 1.4 + i * 0.25, 1.5, n, 60)
    return finish(al.render(s, tail=4.0), None, -18.0, 0.4)


def sting_quest() -> np.ndarray:
    s = al.Score(96)
    s.instrument(0, FLUTE, 100)
    s.instrument(1, HARP, 96)
    s.instrument(2, HORN, 80)
    s.instrument(3, STRINGS, 70)
    a = Arranger(s, 66)
    a.melody(0, 0, [("G5", .5), ("B5", .5), ("D6", .5), ("G6", 2.5)], 90)
    for i, n in enumerate(voicing("G", 55, 7)):
        s.note(1, i * 0.08, 3.0, n, 76)
    for n in voicing("G", 43, 3):
        s.note(2, 1.5, 2.5, n, 72)
    for n in voicing("G", 55, 4):
        s.note(3, 1.5, 2.5, n, 60)
    return finish(al.render(s, tail=3.0), None, -17.0, 0.34)


def sting_lookout() -> np.ndarray:
    s = al.Score(60)
    s.instrument(0, CHOIR, 96)
    s.instrument(1, GLOCK, 80)
    s.instrument(2, STRINGS, 86)
    s.instrument(3, HARP, 90)
    # Acorde de coro que crece (mi menor a do mayor a re a sol).
    for k, c in enumerate(["Em", "C", "D", "Gadd9"]):
        for n in voicing(c, 52, 4):
            s.note(0, k * 1.0, 1.2 if k < 3 else 3.5, n, 60 + k * 10)
            s.note(2, k * 1.0, 1.2 if k < 3 else 3.5, n - 12, 56 + k * 8)
    for i, n in enumerate(voicing("Gadd9", 79, 8)):
        s.note(1, 3.0 + i * 0.12, 1.5, n, 70)
        s.note(3, 3.0 + i * 0.09, 2.5, n - 24, 66)
    return finish(al.render(s, tail=4.0), None, -18.0, 0.45, 0.88)


def sting_sleep() -> np.ndarray:
    s = al.Score(60)
    s.instrument(0, MUSICBOX, 96)
    s.instrument(1, SLOW_STRINGS, 60)
    a = Arranger(s, 77)
    a.melody(0, 0, [("E6", 1), ("C6", 1), ("G5", 1), ("A5", 1), ("F5", 1), ("C6", 2)], 70)
    for n in voicing("F", 53, 4):
        s.note(1, 0, 6.5, n, 50)
    return finish(al.render(s, tail=4.0), None, -21.0, 0.45, 0.9)


def main() -> None:
    out = os.path.abspath(OUT)
    tracks = {
        "menu.ogg": theme_menu,
        "day.ogg": theme_day,
        "night.ogg": theme_night,
        "interior.ogg": theme_interior,
        "sting_discovery.ogg": sting_discovery,
        "sting_quest.ogg": sting_quest,
        "sting_lookout.ogg": sting_lookout,
        "sting_sleep.ogg": sting_sleep,
    }
    only = set(sys.argv[1:])
    for name, fn in tracks.items():
        if only and name not in only:
            continue
        audio = fn()
        al.write_ogg(os.path.join(out, name), audio, quality=5.0)
        print(f"{name}: {len(audio) / al.SR:.1f} s, {al.rms_db(audio):.1f} dB RMS")


if __name__ == "__main__":
    main()
