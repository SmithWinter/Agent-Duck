#!/usr/bin/env python3
"""Synthesize the Vibeduck UI sound cues from scratch.

Every sample is computed here from sine oscillators, exponential envelopes,
one-pole filters and seeded white noise, so the output is original audio with
no samples or downloads. Each cue is rendered as 44.1 kHz, 16-bit mono WAV and
then converted to AAC in a CAF container with afconvert. If afconvert fails,
the WAV is kept instead.

Run from the repository root:

    python3 -I scripts/gen-sounds.py
"""

import math
import random
import struct
import subprocess
import tempfile
import wave
from pathlib import Path

SR = 44100
TARGET_PEAK = 0.6        # about -4.4 dBFS, leaves room for AAC overshoot
PEAK_CEILING = 0.7079    # -3 dBFS, hard limit checked before writing
SEED = 261106

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "Resources" / "Sounds"


# --- building blocks -------------------------------------------------------

def n_samples(seconds):
    return int(round(seconds * SR))


def fade_edges(buf, fade_in_s=0.004, fade_out_s=0.02):
    """Linear fades at both ends so the file never starts or stops with a click."""
    n_in = max(1, int(fade_in_s * SR))
    n_out = max(1, int(fade_out_s * SR))
    total = len(buf)
    for i in range(min(n_in, total)):
        buf[i] *= i / n_in
    for i in range(min(n_out, total)):
        buf[total - 1 - i] *= i / n_out
    return buf


def note_fade(i, total, attack_s=0.003, release_s=0.02):
    """Short attack and release applied inside a single note."""
    a = min(1.0, i / max(1, int(attack_s * SR)))
    r = min(1.0, (total - i) / max(1, int(release_s * SR)))
    return min(a, r)


def mix_into(buf, src, start_s):
    start = int(round(start_s * SR))
    for i, x in enumerate(src):
        j = start + i
        if j < len(buf):
            buf[j] += x
    return buf


def normalize(buf, peak=1.0):
    top = max((abs(x) for x in buf), default=0.0)
    if top > 0:
        scale = peak / top
        for i in range(len(buf)):
            buf[i] *= scale
    return buf


def one_pole_lowpass(buf, cutoff_hz):
    a = 1.0 - math.exp(-2.0 * math.pi * cutoff_hz / SR)
    y = 0.0
    for i, x in enumerate(buf):
        y += a * (x - y)
        buf[i] = y
    return buf


def pluck(freq, dur, amp, decay, harmonic=0.3):
    """Sine with a fast-decaying second partial. Used for notes and chimes."""
    total = n_samples(dur)
    out = [0.0] * total
    for i in range(total):
        t = i / SR
        s = math.sin(2 * math.pi * freq * t) * math.exp(-decay * t)
        s += harmonic * math.sin(4 * math.pi * freq * t) * math.exp(-decay * 2.2 * t)
        out[i] = amp * s * note_fade(i, total)
    return out


def sine_blip(freq, dur, amp, decay):
    total = n_samples(dur)
    out = [0.0] * total
    for i in range(total):
        t = i / SR
        out[i] = amp * math.sin(2 * math.pi * freq * t) * math.exp(-decay * t) * note_fade(i, total, 0.002, 0.01)
    return out


def thunk(dur, amp, f_start, f_end, decay, rng):
    """Low sine with a quick pitch drop, plus a dull, low-passed noise bed."""
    total = n_samples(dur)
    out = [0.0] * total
    phase = 0.0
    lp = 0.0
    for i in range(total):
        t = i / SR
        freq = f_end + (f_start - f_end) * math.exp(-30.0 * t)
        phase += 2 * math.pi * freq / SR
        body = math.sin(phase) * math.exp(-decay * t)
        lp += 0.08 * (rng.uniform(-1.0, 1.0) - lp)
        grit = 0.15 * lp * math.exp(-60.0 * t)
        out[i] = amp * (body + grit) * note_fade(i, total, 0.002, 0.03)
    return out


def sweep_noise(dur, f_start, f_end, envelope, rng):
    """White noise through a two-pole lowpass whose cutoff sweeps over time."""
    total = n_samples(dur)
    out = [0.0] * total
    s1 = 0.0
    s2 = 0.0
    for i in range(total):
        u = i / total
        cutoff = f_start + (f_end - f_start) * u
        a = 1.0 - math.exp(-2.0 * math.pi * cutoff / SR)
        x = rng.uniform(-1.0, 1.0)
        s1 += a * (x - s1)
        s2 += a * (s1 - s2)
        out[i] = s2 * envelope(u)
    return normalize(out, 1.0)


def scaled(buf, gain):
    return [x * gain for x in buf]


# --- cues ------------------------------------------------------------------

def build_reveal(rng):
    """Agent mode on: spy-style whoosh, two plucked minor-third notes, a thunk, a tick."""
    buf = [0.0] * n_samples(1.2)
    mix_into(buf, scaled(sweep_noise(
        0.36, 350.0, 4200.0,
        lambda u: math.sin(math.pi * u) ** 2, rng), 0.35), 0.0)
    mix_into(buf, pluck(587.33, 0.30, 0.50, 9.0), 0.36)   # D5
    mix_into(buf, pluck(698.46, 0.36, 0.50, 8.0), 0.50)   # F5
    mix_into(buf, thunk(0.35, 0.50, 80.0, 45.0, 14.0, rng), 0.55)
    mix_into(buf, sine_blip(3900.0, 0.05, 0.20, 90.0), 0.95)
    return fade_edges(buf, 0.005, 0.12)


def build_suit_down(rng):
    """Agent mode off: quick upward whoosh that cuts off, then a soft high blip."""
    buf = [0.0] * n_samples(0.6)
    mix_into(buf, scaled(sweep_noise(
        0.42, 300.0, 6000.0,
        lambda u: (u ** 2.5) * min(1.0, (1.0 - u) / 0.12), rng), 0.40), 0.0)
    mix_into(buf, sine_blip(1760.0, 0.09, 0.35, 40.0), 0.42)
    return fade_edges(buf, 0.004, 0.08)


def build_stamp(rng):
    """Delivered in Agent mode: short, dull, satisfying thunk."""
    buf = thunk(0.25, 1.0, 95.0, 48.0, 22.0, rng)
    return fade_edges(buf, 0.002, 0.03)


def build_chime(rng):
    """Delivered in Standard mode: soft, clean two-tone chime."""
    buf = [0.0] * n_samples(0.38)
    mix_into(buf, pluck(880.0, 0.30, 0.55, 9.0, harmonic=0.12), 0.0)     # A5
    mix_into(buf, pluck(1318.51, 0.29, 0.45, 10.0, harmonic=0.12), 0.09)  # E6
    return fade_edges(buf, 0.004, 0.06)


def build_error(rng):
    """Failed run: muted, low, descending two-note 'nope'."""
    buf = [0.0] * n_samples(0.30)
    mix_into(buf, pluck(164.81, 0.16, 0.50, 14.0, harmonic=0.2), 0.0)    # E3
    mix_into(buf, pluck(130.81, 0.17, 0.50, 13.0, harmonic=0.2), 0.13)   # C3
    one_pole_lowpass(buf, 900.0)
    return fade_edges(buf, 0.004, 0.04)


CUES = [
    ("reveal", build_reveal),
    ("suit-down", build_suit_down),
    ("stamp", build_stamp),
    ("chime", build_chime),
    ("error", build_error),
]


# --- rendering -------------------------------------------------------------

def render_wav(path, samples):
    """Write float samples in [-1, 1] as 16-bit mono PCM WAV."""
    pcm = [max(-32767, min(32767, int(round(x * 32767)))) for x in samples]
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(struct.pack("<%dh" % len(pcm), *pcm))


def to_caf(wav_path, caf_path):
    """Convert WAV to AAC in CAF. Returns False when afconvert is unavailable or fails."""
    try:
        subprocess.run(
            ["afconvert", "-f", "caff", "-d", "aac", str(wav_path), str(caf_path)],
            check=True, capture_output=True,
        )
        return True
    except (OSError, subprocess.CalledProcessError):
        return False


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    print("%-10s %8s %10s %8s  %s" % ("cue", "dur(s)", "peak(dBFS)", "bytes", "file"))
    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        for index, (name, builder) in enumerate(CUES):
            rng = random.Random(SEED + index)
            buf = normalize(builder(rng), TARGET_PEAK)

            peak = max(abs(x) for x in buf)
            if peak > PEAK_CEILING:
                raise SystemExit("%s peaks at %.4f, above the -3 dBFS ceiling" % (name, peak))

            wav_path = tmp_dir / (name + ".wav")
            render_wav(wav_path, buf)

            caf_path = OUT_DIR / (name + ".caf")
            wav_out = OUT_DIR / (name + ".wav")
            if to_caf(wav_path, caf_path):
                wav_out.unlink(missing_ok=True)
                final = caf_path
            else:
                print("warning: afconvert failed for %s, keeping WAV" % name)
                caf_path.unlink(missing_ok=True)
                wav_out.write_bytes(wav_path.read_bytes())
                final = wav_out

            # Measure the peak of the 16-bit PCM that was rendered.
            with wave.open(str(wav_path), "rb") as w:
                frames = w.readframes(w.getnframes())
            pcm = struct.unpack("<%dh" % (len(frames) // 2), frames)
            peak_db = 20 * math.log10(max(abs(s) for s in pcm) / 32767.0)

            print("%-10s %8.3f %10.2f %8d  %s" % (
                name, len(buf) / SR, peak_db, final.stat().st_size,
                final.relative_to(ROOT)))


if __name__ == "__main__":
    main()
