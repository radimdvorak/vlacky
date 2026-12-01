"""Render the game's original car horn and eight music pieces using Python 3.

Run from the checkout root: py -3.12 tools/generate_audio.py
Use --track SLUG (repeatable) to regenerate only selected recordings.
Overwrites only the nine named WAV files under sounds/effects and sounds/music.
No recorded samples, borrowed tunes, network calls or runtime synthesis.
"""

from array import array
import argparse
from math import exp, pi, sin, sqrt
from pathlib import Path
import random
import sys
import wave

RATE = 22050
TAU = 2 * pi
ROOT = Path(__file__).resolve().parents[1]


def write_wav(path, channels, peak=0.72):
    maximum = max(abs(value) for channel in channels for value in channel)
    scale = min(peak / max(maximum, 0.001), 8.0)
    pcm = array("h")
    for frame in zip(*channels):
        pcm.extend(round(value * scale * 32767) for value in frame)
    if sys.byteorder != "little":
        pcm.byteswap()
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as output:
        output.setnchannels(len(channels))
        output.setsampwidth(2)
        output.setframerate(RATE)
        output.writeframes(pcm.tobytes())
    rms = sqrt(sum(value * value for value in pcm) / len(pcm)) / 32768
    print(f"{path.relative_to(ROOT)}: {len(channels[0]) / RATE:.2f}s, "
          f"{path.stat().st_size:,} bytes, peak {maximum * scale:.3f}, RMS {rms:.3f}")


def horn():
    output = array("f", [0.0]) * round(RATE * 0.48)
    for start, duration in [(0.0, 0.16), (0.23, 0.20)]:
        for index in range(round(duration * RATE)):
            t = index / RATE
            envelope = min(1, t / 0.012) * min(1, (duration - t) / 0.045)
            tone = 0.0
            for frequency in (349.23, 440.0):
                phase = TAU * frequency * t + 0.006 * sin(TAU * 5 * t)
                tone += sin(phase) + 0.19 * sin(2 * phase) + 0.08 * sin(3 * phase)
            output[round(start * RATE) + index] += tone * envelope * 0.24
    write_wav(ROOT / "sounds/effects/car-horn.wav", [output], peak=0.66)


def frequency(note):
    return 440 * 2 ** ((note - 69) / 12)


def music():
    beat = 60 / 88
    bars = 16
    count = round(bars * 4 * beat * RATE)
    left, right = array("f", [0.0]) * count, array("f", [0.0]) * count

    def note(at, midi, duration, volume, pan=0.0, instrument="pluck"):
        start = round(at * beat * RATE)
        seconds = duration * beat
        f = frequency(midi)
        l_gain, r_gain = sqrt((1 - pan) / 2), sqrt((1 + pan) / 2)
        for index in range(round(seconds * RATE)):
            t = index / RATE
            release = min(1.0, (seconds - t) / 0.08)
            if instrument == "pad":
                envelope = min(1, t / 0.16) * min(1, (seconds - t) / 0.28)
                phase = TAU * f * t + 0.008 * sin(TAU * 3.7 * t)
                value = (sin(phase) + 0.11 * sin(2 * phase)) * envelope
            elif instrument == "bass":
                envelope = min(1, t / 0.025) * exp(-t * 3.4) * release
                value = (sin(TAU * f * t) + 0.17 * sin(TAU * f * 2 * t)) * envelope
            else:
                envelope = min(1, t / 0.008) * exp(-t * 3.1) * release
                value = (sin(TAU * f * t) + 0.23 * sin(TAU * f * 2 * t) * exp(-t * 4)
                         + 0.06 * sin(TAU * f * 3 * t) * exp(-t * 6)) * envelope
            value *= volume
            target = (start + index) % count  # Tail wraps into start: seamless loop.
            left[target] += value * l_gain
            right[target] += value * r_gain

    # Original 16-bar D-major toy railway miniature, with breathing room.
    # D6, Gmaj7, Bm7, A6; a second phrase returns quietly home to D6.
    harmony = [([62, 66, 69, 71], 38), ([59, 62, 66, 67], 43),
               ([59, 62, 66, 69], 47), ([57, 61, 64, 66], 45),
               ([62, 66, 69, 71], 38), ([59, 62, 66, 67], 43),
               ([57, 61, 64, 66], 45), ([62, 66, 69, 71], 38)]
    phrases = [
        [(0, 74, 1), (1.5, 78, .5), (2, 81, 1), (3.5, 78, .5), (4, 76, 1), (6, 74, 1.5)],
        [(0, 71, 1), (1.5, 74, .5), (2, 78, 1.5), (4, 76, 1), (5.5, 74, .5), (6, 71, 1.5)],
        [(0, 74, 1.5), (2, 78, 1), (3.5, 81, .5), (4, 78, 1.5), (6, 76, 1.5)],
        [(0, 73, 1), (1.5, 76, .5), (2, 78, 1), (4, 76, 1.5), (6, 73, 1.5)],
        [(0, 78, 1), (1.5, 81, .5), (2, 83, 1), (4, 81, 1), (5.5, 78, .5), (6, 74, 1.5)],
        [(0, 79, 1.5), (2, 78, 1), (3.5, 74, .5), (4, 71, 1.5), (6, 74, 1)],
        [(0, 76, 1), (1.5, 78, .5), (2, 81, 1.5), (4, 78, 1), (5.5, 76, .5), (6, 73, 1.5)],
        [(0, 74, 2), (3, 78, 1), (4.5, 76, .5), (5, 74, 2.5)],
    ]
    for phrase, (chord, bass) in enumerate(harmony):
        origin = phrase * 8
        for i, tone in enumerate(chord):
            note(origin, tone - 12, 7.7, .024, (i - 1.5) * .27, "pad")
        for at in (0, 2, 4, 6):
            note(origin + at, bass if at % 4 == 0 else bass + 7, 1.65, .10, -.12, "bass")
        for at, tone, duration in phrases[phrase]:
            note(origin + at, tone, duration + .55, .10, .16)
        # Sparse little answering notes, quieter and to the opposite side.
        for at, tone in [(1, chord[1] + 12), (3, chord[2] + 12), (5, chord[0] + 12), (7, chord[1] + 12)]:
            note(origin + at + .03, tone, .7, .024, -.36)

    # A very soft brushed "rolling wheels" pulse, never a horn or sharp drum.
    rng = random.Random(1701)
    for step in range(bars * 8):
        start = round((step * .5 + .02) * beat * RATE)
        filtered = 0.0
        for index in range(round(.055 * RATE)):
            t = index / RATE
            filtered = .83 * filtered + .17 * rng.uniform(-1, 1)
            value = filtered * exp(-t * 70) * min(1, t / .004) * .008
            left[(start + index) % count] += value * .8
            right[(start + index) % count] += value

    # Short circular room reflections preserve tails across the loop boundary.
    dry_l, dry_r = left[:], right[:]
    for delay, gain in [(0.121, .13), (0.237, .08), (0.359, .04)]:
        shift = round(delay * RATE)
        for i in range(count):
            left[i] += dry_r[(i - shift) % count] * gain
            right[i] += dry_l[(i - shift) % count] * gain
    write_wav(ROOT / "sounds/music/little-journey.wav", [left, right])


# Original themes: scale-degree melodies, never transcriptions of other games.
# Each has an A/B section and a changed return; rests leave room for play sounds.
PIECES = {
    "sunny-branch": dict(tempo=92, beats=4, key=55, swing=.16, lead="keys",
        chords=[(0, "6"), (9, "m7"), (2, "m7"), (7, "7"), (4, "m7"), (9, "7"), (2, "m7"), (7, "7")],
        motifs=[[(0, 4), (1.5, 6), (2.5, 5)], [(0, 3), (1, 2), (2.5, 0)],
                [(.5, 1), (1.5, 3), (3, 4)], [(0, 2), (2, 1), (3, -1)],
                [(0, 4), (1.5, 7), (3, 6)], [(.5, 5), (2, 4), (3, 2)],
                [(0, 3), (1.5, 1), (2.5, 2)], [(0, 1), (2, -1), (3, 0)]]),
    "platform-waltz": dict(tempo=96, beats=3, key=60, swing=0, lead="musicbox",
        chords=[(0, "maj7"), (5, "6"), (2, "m7"), (7, "7"), (9, "m7"), (4, "m7"), (5, "6"), (7, "7")],
        motifs=[[(0, 0), (1, 2), (2, 4)], [(0, 5), (1.5, 4)],
                [(0, 3), (1, 1), (2, 2)], [(0, 1), (2, -1)],
                [(0, 4), (1, 6), (2, 7)], [(0, 6), (1.5, 4)],
                [(0, 3), (1, 2), (2, 1)], [(0, -1), (1, 1), (2, 0)]]),
    "picnic-express": dict(tempo=100, beats=4, key=53, swing=.08, lead="marimba",
        chords=[(0, "6"), (5, "maj7"), (0, "6"), (7, "7"), (9, "m7"), (2, "m7"), (5, "6"), (7, "7")],
        motifs=[[(0, 2), (.5, 4), (2, 5), (3, 4)], [(0, 3), (1.5, 5), (3, 2)],
                [(.5, 0), (1.5, 2), (3, 4)], [(0, 1), (1, 2), (2.5, -1)],
                [(0, 4), (1.5, 6), (2.5, 7)], [(0, 5), (1, 3), (3, 1)],
                [(.5, 3), (1.5, 2), (3, 0)], [(0, 1), (2, -1), (3, 0)]]),
    "evening-lights": dict(tempo=76, beats=4, key=62, swing=0, lead="keys",
        chords=[(0, "maj7"), (4, "m7"), (5, "maj7"), (0, "6"), (9, "m7"), (2, "m7"), (7, "7"), (0, "maj7")],
        motifs=[[(0, 4), (2, 2)], [(1, 1), (2.5, 4)],
                [(0, 5), (2, 4), (3, 3)], [(0, 2), (2.5, 0)],
                [(.5, 6), (2, 4)], [(0, 3), (2.5, 1)],
                [(0, 2), (2, -1)], [(0, 0), (2.5, 2)]]),
}


MAJOR = (0, 2, 4, 5, 7, 9, 11)
MINOR = (0, 2, 3, 5, 7, 8, 10)
VOICINGS = {"6": (0, 4, 7, 9), "maj7": (0, 4, 7, 11), "m7": (0, 3, 7, 10),
            "7": (0, 4, 7, 10)}


# Four-bar phrases. Each bar gives the chord (offset from tonic in semitones,
# quality) and the melody (start beat, zero-based scale degree, length in beats).
# The opening is a question. Its answer comes home, while the variation leads
# into the bridge. The final return brings both halves of the theme back.
SEASONAL_FORM = ("opening", "answer", "opening", "variation", "bridge", "lift", "opening", "answer")
SEASONAL_PIECES = {
    "snow-bells": dict(tempo=72, key=60, scale=MAJOR, lead="bells", peak=.66,
        arpeggio=((1, 1), (2.5, 2)),
        opening=[
            ((0, "6"), [(0, 2, 1.5), (1.5, 4, .5), (2, 5, .9), (3, 4, .8)]),
            ((9, "m7"), [(0, 2, 1.5), (2, 1, .8), (3, 0, .9)]),
            ((5, "maj7"), [(0, 0, 1), (1, 3, .5), (1.5, 4, .5), (2, 5, 1.6)]),
            ((7, "7"), [(0, 4, 1), (1.5, 3, .5), (2, 1, 1.6)]),
        ],
        answer=[
            ((0, "6"), [(0, 2, 1.5), (1.5, 4, .5), (2, 5, .9), (3, 4, .8)]),
            ((5, "maj7"), [(0, 3, 1.5), (2, 2, .8), (3, 0, .9)]),
            ((7, "7"), [(0, 1, 1), (1.5, 3, .5), (2, 1, .9), (3, -1, .8)]),
            ((0, "6"), [(0, 0, 3.1)]),
        ],
        variation=[
            ((9, "m7"), [(0, 2, 1.5), (1.5, 4, .5), (2, 5, 1.8)]),
            ((5, "maj7"), [(0, 7, 1.5), (1.5, 6, .5), (2, 5, 1.6)]),
            ((2, "m7"), [(0, 3, 1), (1, 2, .8), (2, 1, 1.5)]),
            ((7, "7"), [(0, 4, 1), (1.5, 3, .5), (2, 1, 1.5)]),
        ],
        bridge=[
            ((5, "maj7"), [(0, 5, 1.8), (2, 7, 1), (3, 5, .9)]),
            ((4, "m7"), [(0, 4, 1.8), (2, 6, 1), (3, 4, .9)]),
            ((2, "m7"), [(0, 3, 1.8), (2, 5, 1), (3, 3, .9)]),
            ((7, "7"), [(0, 1, 1.5), (2, 4, 1.5)]),
        ],
        lift=[
            ((9, "m7"), [(0, 2, 1), (1.5, 4, .5), (2, 5, 1.6)]),
            ((5, "maj7"), [(0, 7, 1), (1.5, 5, .5), (2, 3, 1.6)]),
            ((2, "m7"), [(0, 1, 1), (1, 2, .8), (2, 3, 1.5)]),
            ((7, "7"), [(0, 1, 1.5), (2, -1, 1.2)]),
        ]),
    "blossom-morning": dict(tempo=104, key=57, scale=MAJOR, lead="marimba",
        arpeggio=((.75, 1), (2, 2), (3.5, 1)),
        opening=[
            ((0, "6"), [(0, 2, .45), (.5, 4, .75), (1.5, 4, .45), (2, 5, .45), (2.5, 4, 1.1)]),
            ((5, "6"), [(0, 3, .75), (1, 2, .45), (1.5, 1, .45), (2, 0, 1.45)]),
            ((9, "m7"), [(0, 2, .45), (.5, 4, .75), (1.5, 5, .45), (2, 7, 1.6)]),
            ((7, "7"), [(0, 6, .8), (1, 4, .45), (1.5, 3, .45), (2, 1, 1.4)]),
        ],
        answer=[
            ((0, "6"), [(0, 2, .45), (.5, 4, .75), (1.5, 4, .45), (2, 5, .45), (2.5, 4, 1.1)]),
            ((5, "6"), [(0, 3, .75), (1, 2, .45), (1.5, 1, .45), (2, 0, 1.45)]),
            ((7, "7"), [(0, 1, .45), (.5, 3, .8), (1.5, 4, .45), (2, 1, .8), (3, -1, .75)]),
            ((0, "6"), [(0, 0, 1.1), (1.5, 2, .45), (2, 0, 1.5)]),
        ],
        variation=[
            ((9, "m7"), [(0, 2, .45), (.5, 4, .75), (1.5, 4, .45), (2, 5, .45), (2.5, 7, 1.1)]),
            ((5, "6"), [(0, 5, .75), (1, 4, .45), (1.5, 3, .45), (2, 1, 1.45)]),
            ((2, "m7"), [(0, 3, .45), (.5, 5, .8), (1.5, 4, .45), (2, 3, .8), (3, 1, .75)]),
            ((7, "7"), [(0, 4, 1.35), (2, 6, .75), (3, 4, .75)]),
        ],
        bridge=[
            ((5, "maj7"), [(0, 5, 1.35), (1.5, 7, .45), (2, 9, 1.65)]),
            ((0, "6"), [(0, 7, 1.35), (1.5, 5, .45), (2, 4, 1.65)]),
            ((2, "m7"), [(0, 3, .9), (1, 5, .45), (1.5, 7, .45), (2, 8, 1.65)]),
            ((7, "7"), [(0, 6, .9), (1, 4, .9), (2, 3, .75), (3, 1, .75)]),
        ],
        lift=[
            ((9, "m7"), [(0, 2, .45), (.5, 4, .75), (1.5, 5, .45), (2, 7, 1.6)]),
            ((5, "6"), [(0, 5, .75), (1, 3, .45), (1.5, 2, .45), (2, 1, 1.45)]),
            ((2, "m7"), [(0, 1, .45), (.5, 3, .75), (1.5, 5, .45), (2, 3, 1.4)]),
            ((7, "7"), [(0, 1, 1.35), (2, -1, .75), (3, 1, .75)]),
        ]),
    "golden-leaves": dict(tempo=84, key=55, scale=MINOR, lead="keys", peak=.55,
        arpeggio=((1, 2), (2.5, 1)),
        opening=[
            ((0, "m7"), [(0, 4, 1.5), (1.5, 3, .5), (2, 2, 1.7)]),
            ((5, "m7"), [(0, 1, .8), (1, 2, .8), (2, 0, 1.6)]),
            ((8, "maj7"), [(0, 0, 1.5), (1.5, 2, .5), (2, 5, 1.7)]),
            ((10, "7"), [(0, 4, .8), (1, 3, .8), (2, 1, 1.6)]),
        ],
        answer=[
            ((0, "m7"), [(0, 4, 1.5), (1.5, 3, .5), (2, 2, 1.7)]),
            ((8, "maj7"), [(0, 0, .8), (1, 2, .8), (2, 5, 1.6)]),
            ((7, "7"), [(0, 4, 1), (1.5, 3, .5), (2, 1, .9), (3, 1, .75)]),
            ((0, "m7"), [(0, 0, 3.1)]),
        ],
        variation=[
            ((3, "6"), [(0, 4, 1.5), (1.5, 3, .5), (2, 2, 1.7)]),
            ((8, "maj7"), [(0, 5, .8), (1, 4, .8), (2, 2, 1.6)]),
            ((5, "m7"), [(0, 3, 1.5), (1.5, 2, .5), (2, 0, 1.7)]),
            ((10, "7"), [(0, 1, .8), (1, 3, .8), (2, 4, 1.6)]),
        ],
        bridge=[
            ((3, "6"), [(0, 7, 1.5), (1.5, 6, .5), (2, 4, 1.7)]),
            ((8, "maj7"), [(0, 5, .8), (1, 7, .8), (2, 5, 1.6)]),
            ((5, "m7"), [(0, 3, 1.5), (1.5, 5, .5), (2, 7, 1.7)]),
            ((10, "7"), [(0, 6, .8), (1, 4, .8), (2, 3, 1.6)]),
        ],
        lift=[
            ((3, "6"), [(0, 2, .9), (1, 4, .9), (2, 7, 1.6)]),
            ((8, "maj7"), [(0, 5, 1.5), (1.5, 4, .5), (2, 2, 1.7)]),
            ((5, "m7"), [(0, 0, 1.5), (1.5, 2, .5), (2, 3, 1.7)]),
            ((7, "7"), [(0, 4, .9), (1, 3, .9), (2, 1, 1.4)]),
        ]),
}


class Band:
    """Small offline instrument bank; all tails wrap around the musical loop."""

    def __init__(self, tempo, beats, bars=32):
        self.beat = 60 / tempo
        self.count = round(bars * beats * self.beat * RATE)
        self.left = array("f", [0.0]) * self.count
        self.right = array("f", [0.0]) * self.count

    def note(self, at, midi, duration, volume, pan=0, instrument="keys"):
        start = round(at * self.beat * RATE)
        seconds = duration * self.beat
        f = frequency(midi)
        l_gain, r_gain = sqrt((1 - pan) / 2), sqrt((1 + pan) / 2)
        for index in range(round(seconds * RATE)):
            t = index / RATE
            phase = TAU * f * t
            release = min(1, (seconds - t) / .10)
            attack = min(1, t / .012)
            if instrument == "pad":
                envelope = min(1, t / .18) * min(1, (seconds - t) / .3)
                value = (sin(phase) + .08 * sin(phase * 2)) * envelope
            elif instrument == "bass":
                value = (sin(phase) + .15 * sin(2 * phase)) * attack * exp(-t * 3.2) * release
            elif instrument == "musicbox":
                value = (sin(phase) + .13 * sin(phase * 3) * exp(-t * 4)) * attack * exp(-t * 2.8) * release
            elif instrument == "bells":
                value = (sin(phase) + .22 * sin(phase * 2.76) * exp(-t * 7)
                         + .08 * sin(phase * 5.4) * exp(-t * 11)) * attack * exp(-t * 2.2) * release
            elif instrument == "marimba":
                value = (sin(phase) + .28 * sin(phase * 4) * exp(-t * 10)) * attack * exp(-t * 4.4) * release
            else:  # Soft electric piano with a quiet, quickly decaying tine.
                value = (sin(phase + .7 * sin(phase * 2) * exp(-t * 5))
                         + .09 * sin(phase * 3) * exp(-t * 3)) * attack * exp(-t * 2.3) * release
            target = (start + index) % self.count
            self.left[target] += value * volume * l_gain
            self.right[target] += value * volume * r_gain

    def brush(self, at, rng, volume):
        start = round(at * self.beat * RATE)
        filtered = 0.0
        for index in range(round(.075 * RATE)):
            t = index / RATE
            filtered = .87 * filtered + .13 * rng.uniform(-1, 1)
            value = filtered * min(1, t / .006) * exp(-t * 48) * volume
            self.left[(start + index) % self.count] += value * .8
            self.right[(start + index) % self.count] += value

    def finish(self, slug, peak=.72):
        dry_l, dry_r = self.left[:], self.right[:]
        for delay, gain in [(.117, .11), (.229, .07), (.347, .035)]:
            shift = round(delay * RATE)
            for i in range(self.count):
                self.left[i] += dry_r[(i - shift) % self.count] * gain
                self.right[i] += dry_l[(i - shift) % self.count] * gain
        write_wav(ROOT / f"sounds/music/{slug}.wav", [self.left, self.right], peak)


def miniature(slug):
    piece = PIECES[slug]
    beats, key = piece["beats"], piece["key"]
    band = Band(piece["tempo"], beats)
    rng = random.Random(slug)
    for bar in range(32):
        # Four 8-bar sections: A, its answer, a thinner bridge, a warm return.
        section, phrase = divmod(bar, 8)
        origin = bar * beats
        root, quality = piece["chords"][phrase]
        chord = [key + root + n for n in VOICINGS[quality]]
        for i, tone in enumerate(chord):
            band.note(origin + .02 * i, tone - 12, beats - .1, .016, (i - 1.5) * .3, "pad")
        band.note(origin, key + root - 24, .85, .10, -.12, "bass")
        if beats == 4:
            band.note(origin + 2, key + root - 17, .8, .075, -.12, "bass")
        for at in range(1, beats):
            for i, tone in enumerate(chord[:3]):
                band.note(origin + at + .015 * i, tone - 12, .6, .023, -.3, "keys")
        motif = piece["motifs"][(phrase + (2 if section == 2 else 0)) % 8]
        for n, (at, degree) in enumerate(motif):
            if section == 2 and n == 1: continue
            octave, step = divmod(degree, 7)
            tone = key + 12 + MAJOR[step] + octave * 12
            if section == 1 and phrase % 2: tone += 12
            delay = piece["swing"] if at % 1 == .5 else 0
            band.note(origin + at + delay, tone, 1.25 if beats == 4 else .95,
                      .075 if section == 2 else .095, .22, piece["lead"])
        if section in (1, 3) and phrase % 2 == 0:
            band.note(origin + beats - .5 + piece["swing"], chord[1] + 12, .65, .026, -.4, "musicbox")
        for at in range(beats):
            band.brush(origin + at + .02, rng, .004 if slug == "evening-lights" else .008)
    band.finish(slug)


def seasonal_piece(slug):
    piece = SEASONAL_PIECES[slug]
    bars = [bar for phrase in SEASONAL_FORM for bar in piece[phrase]]
    beats = 4
    band = Band(piece["tempo"], beats, len(bars))
    key = piece["key"]
    for index, ((root, quality), melody) in enumerate(bars):
        origin = index * beats
        chord_root = key + root
        chord = [52 + (chord_root + interval - 52) % 12 for interval in VOICINGS[quality]]
        for voice, tone in enumerate(chord[:3]):
            band.note(origin, tone, 3.75, .013, (voice - 1) * .26, "pad")

        band.note(origin, chord_root - 24, 1.2, .072, -.12, "bass")
        if len(melody) > 1:
            band.note(origin + 2, chord_root - 17, .9, .042, -.12, "bass")
            for at, voice in piece["arpeggio"]:
                band.note(origin + at, chord[voice], .58, .027, -.36, "keys")

        for at, degree, length in melody:
            octave, step = divmod(degree, 7)
            tone = key + 12 + piece["scale"][step] + 12 * octave
            volume = .085 if length <= .5 else .11
            band.note(origin + at, tone, length, volume, .14, piece["lead"])
    band.finish(slug, piece.get("peak", .72))


if __name__ == "__main__":
    tracks = ["car-horn", "little-journey", *PIECES, *SEASONAL_PIECES]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--track", action="append", choices=tracks,
                        help="Only render this named recording; repeat to select more.")
    selected = parser.parse_args().track or tracks
    for track in dict.fromkeys(selected):
        if track == "car-horn": horn()
        elif track == "little-journey": music()
        elif track in SEASONAL_PIECES: seasonal_piece(track)
        else: miniature(track)
