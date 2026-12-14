#!/usr/bin/env python3
"""Reproducible build of Czech spoken sky names (Etapa IV-D, optional voice).

Source voice: Piper `cs_CZ-jirka-medium` in the retrained version whose whole
training chain avoids the lessac base (see work/astronomical-sky-iv-voice.md
for the full licence audit with primary-source citations):

    model   rhasspy/piper-voices @ 58a8b9408e89ae616f72cdef2df05ebce43aa58d
            cs/cs_CZ/jirka/medium/cs_CZ-jirka-medium.onnx
            SHA-256 9bc0b76bb8f26e1d542bf7ed2ce8a6c764605a5f6edcc7663bd637d0b684c5d9
    dataset OHF-Voice/voice-datasets, CC0 (own recordings)
    base    en_US-hifi_tts_92-medium, trained from scratch on Hi-Fi TTS
            reader 92 (Cori Samuel), CC BY 4.0 -> attribution required

`cs_CZ-jirka-low` and any pre-retrain copy of jirka-medium still descend from
lessac and must NOT be used; the script fails closed when the downloaded
MODEL_CARD does not name the hifi_tts_92 base or mentions lessac.

The Piper engine (piper1-gpl, GPL-3.0-or-later) is used offline only when
preparing these assets; it is not distributed with the game. The model and
the engine environment live only under %TEMP%\\vlacky-asky4-voice\\, never in
the repository. The script writes:

    data/voice/cs/<voice_key>.ogg       one short Czech sentence per sky name
    data/voice/cs/VOICE_MANIFEST.json   provenance, hashes, texts, durations
    data/voice/cs/VOICE_LICENSE.txt     licence and attribution for the audio

Sentences are "To je <name>." for all 88 constellations and the Big Dipper
asterism (names and voice_keys from data/astronomy/constellations.json),
the five naked-eye planets, the Moon, 16 named bright stars and one safety
sentence about the Sun. Two pronunciation overrides use a phonetic TTS text
while the manifest keeps the correct display name (Betelgeuze is read with
hyphens so espeak-ng does not turn "eu" into a diphthong; Procyon is read
"Prokyon", its standard Czech pronunciation).

Requires the piper-tts engine in the environment, e.g.::

    python -m venv %TEMP%\\vlacky-asky4-voice\\venv
    %TEMP%\\vlacky-asky4-voice\\venv\\Scripts\\pip install piper-tts==1.9.1 soundfile numpy

Audio chain per file: Piper float samples (mono 22.05 kHz) -> trim silence
at -50 dBFS with 30 ms pad -> 10 ms fade in/out -> peak-normalise to
-1 dBFS -> OGG Vorbis (ffmpeg libvorbis -q:a 3 when available, otherwise
libsndfile defaults). Synthesis itself uses the voice card defaults
(noise_scale 0.5, noise_w 0.333) with length_scale 1.15 for a calm, clear
tempo for children. Piper sampling is not bit-deterministic between runs;
the manifest records the SHA-256 of the outputs actually produced here.
"""

import hashlib
import json
import os
import shutil
import subprocess
import sys
import urllib.request
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "data" / "voice" / "cs"
CONSTELLATIONS = ROOT / "data" / "astronomy" / "constellations.json"
WORK_DIR = Path(os.environ.get("TEMP", ".")) / "vlacky-asky4-voice"
MODEL_DIR = WORK_DIR / "model"

MODEL_REVISION = "58a8b9408e89ae616f72cdef2df05ebce43aa58d"
MODEL_REPO = "https://huggingface.co/rhasspy/piper-voices"
MODEL_PATH = "cs/cs_CZ/jirka/medium"
MODEL_ONNX = "cs_CZ-jirka-medium.onnx"
MODEL_ONNX_SHA256 = "9bc0b76bb8f26e1d542bf7ed2ce8a6c764605a5f6edcc7663bd637d0b684c5d9"
MODEL_JSON_SHA256 = "0f3e02a631b1c17b4d6bb2fda7f113d5d52788c6494884f4e376b4b6f50cea1e"

ENGINE_VERSION = "1.9.1"  # pip package piper-tts, offline asset preparation only
LENGTH_SCALE = 1.15  # calm, clear tempo for children (voice default is 1.0)
NOISE_SCALE = 0.5  # voice card default
NOISE_W_SCALE = 0.35  # voice card default is 0.333; rounded for a steady rhythm
PEAK_DBFS = -1.0
TRIM_THRESHOLD = 10 ** (-50 / 20)
EDGE_PAD_MS = 30
FADE_MS = 10
SAMPLE_KEYS = [
    "constellation.leo", "constellation.cas", "constellation.uma",
    "asterism.big_dipper", "planet.jupiter", "planet.saturn", "moon",
    "star.polaris", "star.betelgeuse", "star.sirius", "constellation.ori",
    "safety.sun",
]

# (body_key in descriptors, voice_key, Czech name). The descriptor name_key
# for planets is the bare body_key ("jupiter"); the voice file adds the
# "planet." prefix, see the mapping table in work/astronomical-sky-iv-voice.md.
PLANETS = [
    ("mercury", "planet.mercury", "Merkur"),
    ("venus", "planet.venus", "Venuše"),
    ("mars", "planet.mars", "Mars"),
    ("jupiter", "planet.jupiter", "Jupiter"),
    ("saturn", "planet.saturn", "Saturn"),
]
MOON = ("moon", "Měsíc")  # descriptor name_key "moon" is already the voice_key
# (voice_key, Czech name, HR id of the descriptor name_key "hr<id>").
# HR ids verified against data/astronomy/hyg_stars.bin and the star lists of
# data/astronomy/constellations.json (each is the brightest star of its
# constellation in the game catalog, except Betelgeuse and Castor).
STARS = [
    ("star.polaris", "Polárka", 424),
    ("star.sirius", "Sirius", 2491),
    ("star.vega", "Vega", 7001),
    ("star.arcturus", "Arktur", 5340),
    ("star.capella", "Kapela", 1708),
    ("star.rigel", "Rigel", 1713),
    ("star.betelgeuse", "Betelgeuze", 2061),
    ("star.procyon", "Procyon", 2943),
    ("star.aldebaran", "Aldebaran", 1457),
    ("star.altair", "Altair", 7557),
    ("star.deneb", "Deneb", 7924),
    ("star.regulus", "Regulus", 3982),
    ("star.spica", "Spika", 5056),
    ("star.antares", "Antares", 6134),
    ("star.castor", "Kastor", 2891),
    ("star.pollux", "Pollux", 2990),
]
SAFETY = ("safety.sun", "Na Slunce se obyčejným dalekohledem nikdy nedíváme.")
# Display sentence -> TTS sentence (manifest records both).
TTS_OVERRIDES = {
    "star.betelgeuse": "To je Betelge-u-ze.",
    "star.procyon": "To je Prokyon.",
}

LICENSE_TEXT = """Czech spoken sky names for Vláčky (data/voice/cs/*.ogg)
=======================================================

Short Czech sentences ("To je Lev." and similar) synthesised offline with
the Piper TTS engine (piper1-gpl, GPL-3.0-or-later; the engine itself is
NOT part of this distribution) from the voice cs_CZ-jirka-medium.

Voice model provenance (see VOICE_MANIFEST.json for URLs and hashes):
- Own recordings: OHF-Voice voice-datasets, CC0 1.0 (no conditions).
- Base model en_US-hifi_tts_92-medium, trained from scratch on reader 92
  (Cori Samuel) of the Hi-Fi Multi-Speaker English TTS Dataset by NVIDIA
  Corporation, CC BY 4.0 (https://www.openslr.org/109/). This attribution
  is required by that licence: the base voice in the training chain of
  cs_CZ-jirka-medium is the voice of Cori Samuel from Hi-Fi TTS.

Licence of the base dataset: Creative Commons Attribution 4.0 International
(CC BY 4.0), https://creativecommons.org/licenses/by/4.0/ (dataset page:
https://www.openslr.org/109/).

Changes made for the Vláčky game (CC BY "indicate changes"): the Czech
sentences were synthesised with the Piper engine from the CC0 Czech
recordings fine-tuned from the base above, loudness-normalised and
encoded to OGG/Vorbis. No part of the English Hi-Fi TTS recordings is
redistributed in the game.

The retrained jirka-medium has no lessac ancestry; the older lessac-based
copies of the same file name and cs_CZ-jirka-low were deliberately not
used (documented in work/astronomical-sky-iv-voice.md).

The generated sentence recordings in this folder are prepared for the
game under the same terms as the synthesis chain above: CC0 recordings
data fine-tuned from a CC BY 4.0 base, with the CC BY credit given here.
Piper itself grants no licence over voice models or their output and
takes no position on whether a trained model is a derivative work of its
recordings; both datasets in the chain explicitly permit commercial use
and redistribution, and the project makes no further claim on these
short factual name announcements beyond the credits above.
"""


def sha256_of(path: Path) -> str:
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def download(url: str, target: Path) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    tmp = target.with_suffix(target.suffix + ".tmp")
    print(f"stahuji {url}")
    urllib.request.urlretrieve(url, tmp)
    tmp.replace(target)


def ensure_model(force: bool) -> dict:
    """Download (once, into %TEMP%) and verify the pinned voice model."""
    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    base_url = f"{MODEL_REPO}/resolve/{MODEL_REVISION}/{MODEL_PATH}"
    files = {
        MODEL_ONNX: MODEL_ONNX_SHA256,
        MODEL_ONNX + ".json": MODEL_JSON_SHA256,
        "MODEL_CARD": None,
    }
    for name, expected in files.items():
        path = MODEL_DIR / name
        if force or not path.exists() or (
            expected and sha256_of(path) != expected
        ):
            download(f"{base_url}/{name}", path)
        if expected:
            actual = sha256_of(path)
            if actual != expected:
                raise SystemExit(
                    f"SHA-256 nesedi pro {name}: {actual} != {expected}"
                )
    card = (MODEL_DIR / "MODEL_CARD").read_text(encoding="utf-8")
    if "hifi_tts_92" not in card or "lessac" in card.lower():
        raise SystemExit(
            "MODEL_CARD neodpovídá očištěnému řetězci (chybí hifi_tts_92 "
            "nebo obsahuje lessac); výrobu hlasu zastavuji."
        )
    return {
        "name": "cs_CZ-jirka-medium",
        "repo": MODEL_REPO,
        "revision": MODEL_REVISION,
        "path": MODEL_PATH,
        "onnx_url": f"{base_url}/{MODEL_ONNX}",
        "onnx_sha256": sha256_of(MODEL_DIR / MODEL_ONNX),
        "onnx_json_sha256": sha256_of(MODEL_DIR / (MODEL_ONNX + ".json")),
        "model_card_sha256": sha256_of(MODEL_DIR / "MODEL_CARD"),
        "dataset": "OHF-Voice/voice-datasets (https://github.com/OHF-Voice/voice-datasets)",
        "dataset_license": "CC0 1.0",
        "base_model": "en_US-hifi_tts_92-medium (trained from scratch)",
        "base_dataset": "Hi-Fi Multi-Speaker English TTS, reader 92 Cori Samuel (https://www.openslr.org/109/)",
        "base_dataset_license": "CC BY 4.0 (attribution in VOICE_LICENSE.txt)",
        "training_note": "Finetuned from hifi_tts_92; no lessac ancestry (retrain commit 2f358b6a560e3a913ebf509b2f3344f20b367f94).",
    }


def sentences() -> list:
    catalog = json.loads(CONSTELLATIONS.read_text(encoding="utf-8"))
    out = []
    for entry in catalog["constellations"] + catalog.get("asterisms", []):
        key = entry.get("voice_key", "")
        name = entry.get("name_cs", "")
        if not key or not name:
            raise SystemExit(f"chybí voice_key/name_cs u {entry.get('id')}")
        out.append({
            "voice_key": key,
            "kind": entry.get("kind", "constellation"),
            "text_cs": f"To je {name}.",
        })
    for _body_key, key, name in PLANETS:
        out.append({"voice_key": key, "kind": "planet", "text_cs": f"To je {name}."})
    out.append({"voice_key": MOON[0], "kind": "moon", "text_cs": f"To je {MOON[1]}."})
    for key, name, hr in STARS:
        out.append({
            "voice_key": key,
            "kind": "star",
            "hr_id": hr,
            "text_cs": f"To je {name}.",
        })
    out.append({"voice_key": SAFETY[0], "kind": "safety", "text_cs": SAFETY[1]})
    seen = set()
    for entry in out:
        if entry["voice_key"] in seen:
            raise SystemExit(f"duplicitní voice_key {entry['voice_key']}")
        seen.add(entry["voice_key"])
        entry["tts_text"] = TTS_OVERRIDES.get(entry["voice_key"], entry["text_cs"])
    return out


def postprocess(samples, sample_rate: int):
    """Trim silence, fade the edges and peak-normalise to PEAK_DBFS."""
    import numpy as np

    audio = np.asarray(samples, dtype=np.float32)
    loud = np.flatnonzero(np.abs(audio) > TRIM_THRESHOLD)
    if loud.size == 0:
        raise SystemExit("syntéza je samé ticho")
    pad = int(EDGE_PAD_MS * sample_rate / 1000)
    start = max(0, int(loud[0]) - pad)
    end = min(audio.size, int(loud[-1]) + pad + 1)
    audio = audio[start:end].copy()
    fade = int(FADE_MS * sample_rate / 1000)
    if audio.size > 2 * fade:
        ramp = np.linspace(0.0, 1.0, fade, dtype=np.float32)
        audio[:fade] *= ramp
        audio[-fade:] *= ramp[::-1]
    peak = float(np.max(np.abs(audio)))
    if peak <= 0:
        raise SystemExit("syntéza je samé ticho")
    audio *= (10 ** (PEAK_DBFS / 20)) / peak
    return audio


def encode_ogg(audio, sample_rate: int, target: Path) -> str:
    """Write mono OGG Vorbis; ffmpeg -q:a 3 preferred, libsndfile fallback."""
    ffmpeg = shutil.which("ffmpeg")
    if ffmpeg:
        import soundfile as sf

        WORK_DIR.mkdir(parents=True, exist_ok=True)
        wav_tmp = WORK_DIR / (target.name + ".tmp.wav")
        sf.write(str(wav_tmp), audio, sample_rate, subtype="PCM_16")
        subprocess.run(
            [ffmpeg, "-y", "-v", "error", "-i", str(wav_tmp),
             "-c:a", "libvorbis", "-q:a", "3", "-ac", "1", str(target)],
            check=True,
        )
        wav_tmp.unlink()
        return "ffmpeg libvorbis -q:a 3"
    import soundfile as sf

    sf.write(str(target), audio, sample_rate, format="OGG", subtype="VORBIS")
    return "libsndfile OGG/VORBIS (default quality)"


def check_outputs(manifest_path: Path) -> int:
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    failures = 0
    for entry in manifest["sentences"]:
        path = OUT_DIR / entry["file"]
        if not path.exists():
            print(f"CHYBÍ {entry['file']}")
            failures += 1
        elif sha256_of(path) != entry["sha256"]:
            print(f"SHA nesedí {entry['file']}")
            failures += 1
    total = sum((OUT_DIR / e["file"]).stat().st_size
                for e in manifest["sentences"] if (OUT_DIR / e["file"]).exists())
    print(f"kontrola: {len(manifest['sentences'])} záznamů, "
          f"selhání {failures}, celkem {total} bytů")
    return 1 if failures else 0


def main(argv) -> int:
    args = argv[1:]
    manifest_path = OUT_DIR / "VOICE_MANIFEST.json"
    if "--check" in args:
        # Offline verification of the shipped OGG files only: the
        # downloaded ONNX model must not be required (review P1 #4).
        return check_outputs(manifest_path)
    model_info = ensure_model(force="--force" in args)
    limit = None
    for arg in args:
        if arg.startswith("--limit="):
            limit = int(arg.split("=", 1)[1])
    try:
        from piper_tts import PiperVoice, SynthesisConfig
    except ImportError:
        raise SystemExit(
            "chybí balíček piper-tts; viz hlavička skriptu (venv v %TEMP%)"
        )
    import piper_tts

    voice = PiperVoice.load(str(MODEL_DIR / MODEL_ONNX))
    config = SynthesisConfig(
        length_scale=LENGTH_SCALE,
        noise_scale=NOISE_SCALE,
        noise_w_scale=NOISE_W_SCALE,
        normalize_audio=False,
    )
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    entries = sentences()
    if limit is not None:
        entries = entries[:limit]
    records = []
    encoder = None
    for entry in entries:
        chunks = list(voice.synthesize(entry["tts_text"], syn_config=config))
        if not chunks:
            raise SystemExit(f"prázdná syntéza pro {entry['voice_key']}")
        rate = chunks[0].sample_rate
        samples = []
        for chunk in chunks:
            if chunk.sample_rate != rate or chunk.sample_channels != 1:
                raise SystemExit(f"neočekávaný formát u {entry['voice_key']}")
            samples.append(chunk.audio_float_array)
        import numpy as np

        audio = postprocess(np.concatenate(samples), rate)
        duration = audio.size / rate
        if not 0.3 <= duration <= 10.0:
            raise SystemExit(
                f"nedůvěryhodná délka {duration:.2f}s u {entry['voice_key']}"
            )
        target = OUT_DIR / f"{entry['voice_key']}.ogg"
        encoder = encode_ogg(audio, rate, target)
        record = dict(entry)
        record.update({
            "file": target.name,
            "sha256": sha256_of(target),
            "bytes": target.stat().st_size,
            "duration_s": round(duration, 3),
            "sample_rate": rate,
            "channels": 1,
        })
        records.append(record)
        print(f"{entry['voice_key']}: {duration:.2f}s, {target.stat().st_size} B")
    manifest = {
        "format": "VLACKY_VOICE_CS_V1",
        "language": "cs",
        "engine": {
            "package": "piper-tts (OHF-Voice/piper1-gpl, GPL-3.0-or-later)",
            "version": getattr(piper_tts, "__version__", ENGINE_VERSION),
            "used_offline_only": True,
            "distributed_with_game": False,
        },
        "model": model_info,
        "synthesis": {
            "length_scale": LENGTH_SCALE,
            "noise_scale": NOISE_SCALE,
            "noise_w_scale": NOISE_W_SCALE,
            "normalize_audio": False,
            "peak_dbfs": PEAK_DBFS,
            "trim_threshold_dbfs": -50,
            "edge_pad_ms": EDGE_PAD_MS,
            "fade_ms": FADE_MS,
            "encoder": encoder,
        },
        "sentences": records,
    }
    manifest_path.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=1) + "\n",
        encoding="utf-8",
    )
    (OUT_DIR / "VOICE_LICENSE.txt").write_text(LICENSE_TEXT, encoding="utf-8")
    total = sum(r["bytes"] for r in records)
    print(f"hotovo: {len(records)} souborů, {total} bytů celkem")
    if "--samples-dir=" in " ".join(args):
        samples_dir = Path(next(
            a.split("=", 1)[1] for a in args if a.startswith("--samples-dir=")
        ))
        samples_dir.mkdir(parents=True, exist_ok=True)
        by_key = {r["voice_key"]: r for r in records}
        for key in SAMPLE_KEYS:
            if key in by_key:
                shutil.copy2(OUT_DIR / by_key[key]["file"], samples_dir)
        print(f"vzorky zkopírovány do {samples_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
