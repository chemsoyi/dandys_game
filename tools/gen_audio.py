"""Generates all of Garden Guard's music and sound effects as .wav files.

Everything is synthesised from scratch (original melodies, simple chiptune
oscillators), so there are no third-party assets or licences involved.

    python tools/gen_audio.py          # writes into ./audio/
"""

import math
import os
import random
import struct
import wave

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")
random.seed(1234)

NOTE = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6,
        "Gb": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}


def midi(name):
    return 12 * (int(name[-1]) + 1) + NOTE[name[:-1]]


def freq(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def osc(kind, p, duty=0.5):
    p %= 1.0
    if kind == "sine":
        return math.sin(2 * math.pi * p)
    if kind == "square":
        return 1.0 if p < duty else -1.0
    if kind == "tri":
        return 4 * abs(p - 0.5) - 1
    return 2 * p - 1  # saw


def tone(buf, start, dur, f0, f1=None, kind="square", vol=0.3, a=0.005, d=0.05, s=0.6,
         r=0.05, duty=0.5, vib=0.0, wrap=False):
    n = int((dur + r) * SR)
    st = int(start * SR)
    L = len(buf)
    phase = 0.0
    for i in range(n):
        t = i / SR
        f = f0 if f1 is None else f0 + (f1 - f0) * min(1.0, t / max(dur, 1e-4))
        if vib:
            f *= 1 + vib * math.sin(2 * math.pi * 5.5 * t)
        phase += f / SR
        if t < a:
            e = t / a
        elif t < a + d:
            e = 1 - (1 - s) * (t - a) / d
        elif t < dur:
            e = s
        else:
            e = s * max(0.0, 1 - (t - dur) / r)
        idx = st + i
        if idx >= L:
            if not wrap:
                break
            idx %= L
        buf[idx] += vol * e * osc(kind, phase, duty)


def noise(buf, start, dur, vol=0.3, lp=0.5, hp=False, wrap=False, curve=1.0):
    n = int(dur * SR)
    st = int(start * SR)
    L = len(buf)
    y = 0.0
    for i in range(n):
        x = random.uniform(-1, 1)
        y += lp * (x - y)
        v = (x - y) if hp else y
        e = (1 - i / n) ** curve
        idx = st + i
        if idx >= L:
            if not wrap:
                break
            idx %= L
        buf[idx] += vol * e * v


def save(name, buf, gain=1.0):
    os.makedirs(OUT, exist_ok=True)
    peak = max(1e-6, max(abs(x) for x in buf))
    norm = min(1.0, 0.9 / peak) * gain
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        frames = bytearray()
        for x in buf:
            v = math.tanh(x * norm * 1.2) / math.tanh(1.2)
            frames += struct.pack("<h", int(max(-1.0, min(1.0, v)) * 32000))
        w.writeframes(bytes(frames))
    print("wrote", name, f"{len(buf) / SR:.2f}s")


def blank(seconds):
    return [0.0] * int(seconds * SR)


# ------------------------------------------------------------------ drums

def kick(buf, t, vol=0.7, wrap=True):
    tone(buf, t, 0.12, 150, 45, kind="sine", vol=vol, a=0.001, d=0.1, s=0.0, r=0.04, wrap=wrap)


def snare(buf, t, vol=0.35, wrap=True):
    noise(buf, t, 0.13, vol=vol, lp=0.7, wrap=wrap, curve=1.5)
    tone(buf, t, 0.05, 200, 160, kind="tri", vol=vol * 0.6, a=0.001, d=0.04, s=0.0, wrap=wrap)


def hat(buf, t, vol=0.12, wrap=True):
    noise(buf, t, 0.035, vol=vol, lp=0.6, hp=True, wrap=wrap, curve=2.0)


# ------------------------------------------------------------------ music

CHORD = {"C": (36, (0, 4, 7)), "Am": (33, (0, 3, 7)), "F": (29, (0, 4, 7)), "G": (31, (0, 4, 7)),
         "Em": (28, (0, 3, 7)), "E": (28, (0, 4, 7)), "Dm": (38 - 12, (0, 3, 7))}


def song(bpm, chords, melody, lead="square", lead_vol=0.22, duty=0.5, bass="eighths",
         drums="pop", arp=True, pad_vol=0.07):
    beat = 60.0 / bpm
    bars = len(chords)
    buf = blank(bars * 4 * beat)
    # melody: list of (note-or-None, beats)
    t = 0.0
    for n, b in melody:
        if n:
            tone(buf, t, b * beat * 0.92, freq(midi(n)), kind=lead, vol=lead_vol, duty=duty,
                 a=0.01, d=0.08, s=0.7, r=0.06, vib=0.004, wrap=True)
        t += b * beat
    for i, c in enumerate(chords):
        root, iv = CHORD[c]
        bar_t = i * 4 * beat
        # bass
        if bass == "eighths":
            for k in range(8):
                n = root + (12 if k % 2 else 0)
                tone(buf, bar_t + k * beat / 2, beat / 2 * 0.8, freq(n + 12), kind="tri", vol=0.3,
                     a=0.005, d=0.05, s=0.7, r=0.03, wrap=True)
        elif bass == "drive":
            for k in range(8):
                tone(buf, bar_t + k * beat / 2, beat / 2 * 0.7, freq(root + 12), kind="saw", vol=0.16,
                     a=0.003, d=0.06, s=0.5, r=0.03, wrap=True)
                tone(buf, bar_t + k * beat / 2, beat / 2 * 0.7, freq(root + 12), kind="tri", vol=0.2,
                     a=0.003, d=0.06, s=0.6, r=0.03, wrap=True)
        else:  # soft whole notes
            tone(buf, bar_t, 4 * beat * 0.95, freq(root + 12), kind="sine", vol=0.35,
                 a=0.05, d=0.3, s=0.7, r=0.2, wrap=True)
        # arpeggio pad
        if arp:
            steps = 16 if bpm >= 120 else 8
            for k in range(steps):
                n = root + 24 + iv[k % 3] + (12 if (k // 3) % 2 else 0)
                tone(buf, bar_t + k * 4 * beat / steps, 4 * beat / steps * 0.9, freq(n), kind="tri",
                     vol=pad_vol, a=0.005, d=0.05, s=0.5, r=0.04, wrap=True)
        # drums
        for k in range(4):
            bt = bar_t + k * beat
            if drums == "pop":
                if k in (0, 2):
                    kick(buf, bt)
                else:
                    snare(buf, bt)
                hat(buf, bt + beat / 2)
                hat(buf, bt, 0.08)
            elif drums == "drive":
                kick(buf, bt, 0.8)
                if k in (1, 3):
                    snare(buf, bt, 0.4)
                for h in range(4):
                    hat(buf, bt + h * beat / 4, 0.1 if h % 2 else 0.06)
            else:  # soft shaker
                hat(buf, bt + beat / 2, 0.05)
                if k == 0:
                    kick(buf, bt, 0.35)
    return buf


def music():
    battle_mel = [
        ("E5", .5), ("G5", .5), ("C6", 1), ("B5", .5), ("G5", .5), ("E5", 1),
        ("A5", 1), ("G5", .5), ("E5", .5), ("C5", 1), ("E5", 1),
        ("F5", .5), ("A5", .5), ("C6", 1), ("A5", .5), ("F5", .5), ("A5", 1),
        ("G5", 1.5), ("F5", .5), ("E5", 1), ("D5", 1),
        ("E5", .5), ("G5", .5), ("C6", 1), ("D6", .5), ("C6", .5), ("B5", 1),
        ("A5", .5), ("B5", .5), ("C6", 1), ("E6", 1), ("C6", 1),
        ("A5", .5), ("C6", .5), ("F6", 1), ("E6", .5), ("D6", .5), ("C6", 1),
        ("B5", 1), ("D6", 1), ("G5", 2),
        ("C6", 1), ("A5", .5), ("C6", .5), ("F6", 2),
        ("D6", 1), ("B5", .5), ("D6", .5), ("G6", 2),
        ("E6", .5), ("D6", .5), ("B5", 1), ("G5", .5), ("B5", .5), ("E6", 1),
        ("C6", 1.5), ("B5", .5), ("A5", 2),
        ("F5", .5), ("A5", .5), ("C6", .5), ("F6", .5), ("E6", 1), ("C6", 1),
        ("D6", .5), ("B5", .5), ("G5", 1), ("B5", 1), ("D6", 1),
        ("E6", 1), ("D6", .5), ("C6", .5), ("G5", 1), ("E5", 1),
        ("C6", 2), (None, 2),
    ]
    battle_chords = ["C", "Am", "F", "G", "C", "Am", "F", "G", "F", "G", "Em", "Am", "F", "G", "C", "C"]
    save("music_battle", song(140, battle_chords, battle_mel, lead="square", duty=0.5), 0.8)

    menu_mel = [
        ("G4", 1), ("C5", 1), ("E5", 2),
        ("D5", 1), ("B4", 1), ("G4", 2),
        ("A4", 1), ("C5", 1), ("E5", 1.5), ("D5", .5),
        ("C5", 2), ("A4", 2),
        ("E5", 1), ("G5", 1), ("E5", 1), ("C5", 1),
        ("D5", 1.5), ("E5", .5), ("D5", 1), ("B4", 1),
        ("A4", 1), ("C5", 1), ("F5", 1), ("E5", 1),
        ("C5", 3), (None, 1),
    ]
    menu_chords = ["C", "G", "Am", "F", "C", "G", "F", "C"]
    save("music_menu", song(96, menu_chords, menu_mel, lead="tri", lead_vol=0.3, bass="soft",
                            drums="soft", pad_vol=0.06), 0.7)

    boss_mel = [
        ("A4", .5), ("A4", .5), ("C5", .5), ("E5", .5), ("A5", 1), ("G5", .5), ("E5", .5),
        ("F5", .5), ("E5", .5), ("D5", .5), ("C5", .5), ("D5", 1), ("E5", 1),
        ("F5", .5), ("F5", .5), ("A5", .5), ("C6", .5), ("A5", 1), ("F5", 1),
        ("G5", .5), ("G5", .5), ("B5", .5), ("D6", .5), ("B5", 1), ("G5", 1),
        ("A5", .5), ("E5", .5), ("A5", .5), ("C6", .5), ("B5", .5), ("A5", .5), ("G5", .5), ("E5", .5),
        ("F5", 1), ("E5", .5), ("D5", .5), ("E5", 2),
        ("G#5", .5), ("B5", .5), ("E6", 1), ("D6", .5), ("B5", .5), ("G#5", 1),
        ("E5", .5), ("G#5", .5), ("B5", .5), ("D6", .5), ("E6", 2),
    ]
    boss_chords = ["Am", "Am", "F", "G", "Am", "Am", "E", "E"]
    save("music_boss", song(160, boss_chords, boss_mel, lead="square", duty=0.25, lead_vol=0.2,
                            bass="drive", drums="drive"), 0.85)


# ------------------------------------------------------------------ jingles & sfx

def sfx():
    b = blank(0.2)
    tone(b, 0, 0.14, 300, 750, kind="square", vol=0.3, duty=0.25, a=0.002, d=0.1, s=0.3, r=0.04)
    save("sfx_jump", b)

    b = blank(0.35)
    tone(b, 0, 0.16, 160, 50, kind="sine", vol=0.8, a=0.001, d=0.15, s=0.0, r=0.03)
    noise(b, 0, 0.08, vol=0.4, lp=0.4)
    tone(b, 0.05, 0.2, 250, 600, kind="tri", vol=0.25, vib=0.08, a=0.002, d=0.15, s=0.3, r=0.05)
    save("sfx_stomp", b)

    b = blank(0.08)
    noise(b, 0, 0.06, vol=0.6, lp=0.8, curve=2.0)
    tone(b, 0, 0.04, 900, 500, kind="square", vol=0.15, a=0.001, d=0.03, s=0.0)
    save("sfx_hit", b)

    b = blank(0.2)
    tone(b, 0, 0.12, 700, 180, kind="sine", vol=0.6, a=0.001, d=0.1, s=0.1, r=0.04)
    noise(b, 0, 0.1, vol=0.25, lp=0.5)
    save("sfx_pop", b)

    b = blank(0.25)
    tone(b, 0, 0.07, 1320, kind="tri", vol=0.4, a=0.002, d=0.05, s=0.4, r=0.05)
    tone(b, 0.06, 0.12, 1760, kind="tri", vol=0.4, a=0.002, d=0.08, s=0.3, r=0.06)
    save("sfx_gem", b)

    b = blank(0.5)
    for i, n in enumerate(["C5", "E5", "G5", "C6"]):
        tone(b, i * 0.08, 0.12, freq(midi(n)), kind="tri", vol=0.4, a=0.003, d=0.06, s=0.5, r=0.08)
    save("sfx_heart", b)

    b = blank(0.9)
    for i, n in enumerate(["C5", "E5", "G5", "C6", "E6"]):
        tone(b, i * 0.07, 0.25 if i == 4 else 0.1, freq(midi(n)), kind="square", duty=0.25, vol=0.25,
             a=0.003, d=0.05, s=0.6, r=0.15)
    tone(b, 0.35, 0.4, freq(midi("G6")), kind="tri", vol=0.2, vib=0.01, r=0.2)
    save("sfx_levelup", b)

    b = blank(0.35)
    tone(b, 0, 0.25, 260, 110, kind="saw", vol=0.35, vib=0.05, a=0.002, d=0.1, s=0.6, r=0.06)
    noise(b, 0, 0.1, vol=0.2, lp=0.3)
    save("sfx_hurt", b)

    b = blank(0.12)
    tone(b, 0, 0.08, 1400, 700, kind="square", duty=0.15, vol=0.25, a=0.001, d=0.06, s=0.2, r=0.02)
    save("sfx_zap", b)

    b = blank(0.2)
    noise(b, 0, 0.18, vol=0.5, lp=0.15, curve=0.7)
    tone(b, 0, 0.15, 500, 900, kind="sine", vol=0.1)
    save("sfx_whoosh", b)

    b = blank(0.45)
    tone(b, 0, 0.3, 110, 40, kind="sine", vol=0.8, a=0.002, d=0.25, s=0.1, r=0.1)
    noise(b, 0, 0.25, vol=0.35, lp=0.2)
    save("sfx_boom", b)

    b = blank(0.9)
    tone(b, 0, 0.6, 90, 30, kind="sine", vol=0.9, a=0.002, d=0.5, s=0.2, r=0.2)
    noise(b, 0, 0.6, vol=0.5, lp=0.12, curve=1.2)
    tone(b, 0, 0.3, 60, 35, kind="saw", vol=0.2)
    save("sfx_slam", b)

    b = blank(1.2)
    tone(b, 0, 0.9, 140, 70, kind="saw", vol=0.35, vib=0.12, a=0.05, d=0.3, s=0.8, r=0.2)
    tone(b, 0, 0.9, 147, 73, kind="saw", vol=0.3, vib=0.1, a=0.05, d=0.3, s=0.8, r=0.2)
    noise(b, 0, 1.0, vol=0.15, lp=0.1, curve=0.6)
    save("sfx_roar", b)

    b = blank(0.5)
    tone(b, 0, 0.35, 880, 660, kind="square", duty=0.3, vol=0.18, vib=0.03, a=0.01, d=0.1, s=0.7, r=0.1)
    save("sfx_warn", b)

    b = blank(1.3)
    tone(b, 0, 0.45, freq(midi("A3")), kind="saw", vol=0.3, a=0.03, d=0.1, s=0.8, r=0.08)
    tone(b, 0.5, 0.6, freq(midi("D4")), kind="saw", vol=0.3, a=0.03, d=0.1, s=0.8, r=0.15)
    tone(b, 0, 0.45, freq(midi("A2")), kind="square", vol=0.15, a=0.03, r=0.08)
    tone(b, 0.5, 0.6, freq(midi("D3")), kind="square", vol=0.15, a=0.03, r=0.15)
    save("sfx_horn", b)

    b = blank(0.08)
    tone(b, 0, 0.04, 1000, 1300, kind="square", duty=0.25, vol=0.25, a=0.001, d=0.03, s=0.2, r=0.02)
    save("sfx_click", b)

    b = blank(0.4)
    noise(b, 0, 0.35, vol=0.3, lp=0.25, curve=0.5)
    tone(b, 0, 0.35, 120, 260, kind="sine", vol=0.2)
    save("sfx_spawn", b)

    b = blank(0.25)
    noise(b, 0, 0.2, vol=0.5, lp=0.35, curve=0.8)
    tone(b, 0, 0.18, 700, 1400, kind="sine", vol=0.15)
    save("sfx_dash", b)

    b = blank(0.5)
    tone(b, 0, 0.35, 180, 720, kind="sine", vol=0.6, vib=0.12, a=0.002, d=0.2, s=0.5, r=0.1)
    tone(b, 0, 0.3, 360, 1440, kind="tri", vol=0.15, vib=0.12)
    save("sfx_boing", b)

    b = blank(0.4)
    tone(b, 0, 0.05, 1568, kind="tri", vol=0.4, a=0.001, d=0.04, s=0.5, r=0.3)
    tone(b, 0, 0.05, 3136, kind="sine", vol=0.12, a=0.001, d=0.04, s=0.4, r=0.25)
    save("sfx_combo", b)

    b = blank(1.0)
    tone(b, 0, 0.08, 220, 160, kind="square", vol=0.2, a=0.001, d=0.06, s=0.2)
    for i, n in enumerate(["G5", "C6", "E6", "G6", "C7"]):
        tone(b, 0.1 + i * 0.06, 0.1, freq(midi(n)), kind="tri", vol=0.3, a=0.002, d=0.05, s=0.5, r=0.2)
    save("sfx_chest", b)

    b = blank(1.0)
    tone(b, 0, 0.5, 300, 1200, kind="square", duty=0.3, vol=0.18, vib=0.02, a=0.01, d=0.2, s=0.7, r=0.1)
    for i, n in enumerate(["C6", "E6", "G6", "C7"]):
        tone(b, 0.45 + i * 0.07, 0.1, freq(midi(n)), kind="tri", vol=0.25, r=0.12)
    save("sfx_powerup", b)

    b = blank(0.3)
    noise(b, 0, 0.12, vol=0.4, lp=0.3, curve=1.5)
    tone(b, 0, 0.15, 400, 150, kind="square", duty=0.3, vol=0.25, a=0.002, d=0.1, s=0.2, r=0.04)
    save("sfx_spit", b)

    b = blank(0.4)
    noise(b, 0, 0.3, vol=0.6, lp=0.2, curve=1.2)
    tone(b, 0, 0.2, 160, 60, kind="sine", vol=0.5, a=0.001, d=0.15, s=0.1, r=0.05)
    save("sfx_splat", b)

    b = blank(2.6)
    for i, n in enumerate(["C5", "E5", "G5", "C6"]):
        tone(b, i * 0.13, 0.12, freq(midi(n)), kind="square", duty=0.25, vol=0.25, r=0.05)
    for n in ["C5", "E5", "G5", "C6"]:
        tone(b, 0.6, 1.4, freq(midi(n)), kind="tri", vol=0.18, vib=0.01, a=0.02, d=0.3, s=0.7, r=0.5)
    tone(b, 0.6, 1.4, freq(midi("C3")), kind="tri", vol=0.3, r=0.5)
    save("sfx_victory", b)

    b = blank(2.4)
    for i, n in enumerate(["G4", "F#4", "F4", "E4"]):
        tone(b, i * 0.4, 0.5 if i < 3 else 1.2, freq(midi(n)), kind="saw", vol=0.22, vib=0.02,
             a=0.02, d=0.1, s=0.7, r=0.25)
    tone(b, 1.2, 1.2, freq(midi("E2")), kind="tri", vol=0.3, r=0.4)
    save("sfx_defeat", b)


if __name__ == "__main__":
    sfx()
    music()
