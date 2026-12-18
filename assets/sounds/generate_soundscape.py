#!/usr/bin/env python3
"""NukaOS v2.0 Original Minimalist Soundscape Synthesizer (Pure Stdlib Physical-Modeling DSP).

Generates 7 restrained, high-craft interaction soundscapes inspired by luxury mechanical
horology and warm matte marimba/glass overtones (44.1 kHz 16-bit PCM WAV, ~100 KiB total).
Zero external dependencies, 100% deterministic, zero copyright encumbrance.
"""

from __future__ import annotations

import math
from pathlib import Path
import struct
import wave

SR = 44100
OUT_DIR = Path(__file__).resolve().parent / "derived"


def _write_wav(path: Path, samples: list[float]) -> int:
    path.parent.mkdir(parents=True, exist_ok=True)
    # Soft limiter + subtle 2ms fade-in/out to guarantee zero clicks
    n = len(samples)
    fade = min(int(SR * 0.002), n // 4)
    pcm = bytearray()
    for i, s in enumerate(samples):
        if i < fade:
            s *= i / max(1, fade)
        elif i >= n - fade:
            s *= (n - 1 - i) / max(1, fade)
        # Soft tanh saturation for silky headroom
        v = math.tanh(s)
        iv = max(-32767, min(32767, int(round(v * 32767.0))))
        pcm.extend(struct.pack("<h", iv))
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(bytes(pcm))
    return path.stat().st_size


def _bell(t: float, freq: float, decay: float, amp: float, harmonics: tuple[tuple[float, float, float], ...] = ()) -> float:
    if t < 0.0:
        return 0.0
    env = math.exp(-t / decay) * (1.0 - math.exp(-t / 0.003))
    val = math.sin(2.0 * math.pi * freq * t) * env
    for mult, h_amp, h_decay in harmonics:
        h_env = math.exp(-t / h_decay) * (1.0 - math.exp(-t / 0.002))
        val += h_amp * math.sin(2.0 * math.pi * (freq * mult) * t) * h_env
    return amp * val


def _apply_micro_reverb(samples: list[float], wet: float = 0.14) -> list[float]:
    delays = (int(SR * 0.017), int(SR * 0.029), int(SR * 0.043))
    gains = (0.45, 0.30, 0.18)
    out = list(samples)
    n = len(samples)
    for d, g in zip(delays, gains):
        for i in range(d, n):
            out[i] += samples[i - d] * g * wet
    return out


def synth_workspace_switch() -> list[float]:
    """45ms ultra-soft damped wooden/air micro-tick."""
    n = int(SR * 0.048)
    buf = []
    for i in range(n):
        t = i / SR
        # Gentle pitch glide 420Hz -> 240Hz with ultra-fast warm decay
        f = 240.0 + 180.0 * math.exp(-t / 0.008)
        s = 0.22 * math.sin(2.0 * math.pi * f * t) * math.exp(-t / 0.011)
        s += 0.07 * math.sin(2.0 * math.pi * 880.0 * t) * math.exp(-t / 0.005)
        buf.append(s)
    return buf


def synth_screenshot_shutter() -> list[float]:
    """95ms precision two-stage damped mechanical camera leaf shutter."""
    n = int(SR * 0.095)
    buf = [0.0] * n
    # Deterministic LCG micro-noise filtered via resonant body
    state = 0x51A7C0DE
    prev = 0.0
    for i in range(n):
        t = i / SR
        state = (1664525 * state + 1013904223) & 0xFFFFFFFF
        noise = ((state / 0xFFFFFFFF) * 2.0 - 1.0)
        # 1-pole gentle low-pass
        lp = 0.28 * noise + 0.72 * prev
        prev = lp
        # Stage 1: shutter open (0ms), Stage 2: damped close (34ms)
        e1 = math.exp(-t / 0.007)
        t2 = t - 0.034
        e2 = math.exp(-t2 / 0.010) if t2 >= 0.0 else 0.0
        click1 = (0.34 * lp + 0.18 * math.sin(2.0 * math.pi * 1180.0 * t)) * e1
        click2 = (0.28 * lp + 0.16 * math.sin(2.0 * math.pi * 760.0 * max(0.0, t2))) * e2
        buf[i] = click1 + click2
    return buf


def synth_ai_done() -> list[float]:
    """260ms warm champagne A4 -> E5 major-ninth harmonic chime."""
    n = int(SR * 0.280)
    harm = ((2.0, 0.22, 0.065), (3.0, 0.08, 0.035))
    buf = []
    for i in range(n):
        t = i / SR
        s = _bell(t, 440.0, 0.095, 0.24, harm)
        s += _bell(t - 0.068, 659.25, 0.115, 0.26, harm)
        s += _bell(t - 0.092, 987.77, 0.090, 0.09)
        buf.append(s)
    return _apply_micro_reverb(buf, wet=0.18)


def synth_mail_arrive() -> list[float]:
    """185ms delicate frosted-glass tap (D5 + soft octave shimmer)."""
    n = int(SR * 0.185)
    harm = ((2.0, 0.18, 0.045), (2.756, 0.05, 0.020))
    buf = [_bell(i / SR, 587.33, 0.062, 0.26, harm) for i in range(n)]
    return _apply_micro_reverb(buf, wet=0.14)


def synth_approval_prompt() -> list[float]:
    """220ms attentive yet calm double amber pulse (G4 -> B4)."""
    n = int(SR * 0.220)
    harm = ((2.0, 0.16, 0.035),)
    buf = []
    for i in range(n):
        t = i / SR
        s = _bell(t, 392.0, 0.048, 0.28, harm)
        s += _bell(t - 0.075, 493.88, 0.075, 0.30, harm)
        buf.append(s)
    return _apply_micro_reverb(buf, wet=0.12)


def synth_notify_soft() -> list[float]:
    """125ms understated frosted harmonic droplet (C5)."""
    n = int(SR * 0.125)
    harm = ((2.0, 0.14, 0.032),)
    buf = [_bell(i / SR, 523.25, 0.042, 0.22, harm) for i in range(n)]
    return _apply_micro_reverb(buf, wet=0.10)


def synth_error_low() -> list[float]:
    """230ms calm descending low-frequency alert (F3 -> C3)."""
    n = int(SR * 0.230)
    harm = ((2.0, 0.20, 0.055),)
    buf = []
    for i in range(n):
        t = i / SR
        s = _bell(t, 174.61, 0.068, 0.30, harm)
        s += _bell(t - 0.078, 130.81, 0.095, 0.32, harm)
        buf.append(s)
    return _apply_micro_reverb(buf, wet=0.10)


SOUNDS = {
    "workspace-switch": synth_workspace_switch,
    "screenshot-shutter": synth_screenshot_shutter,
    "ai-done": synth_ai_done,
    "mail-arrive": synth_mail_arrive,
    "approval-prompt": synth_approval_prompt,
    "notify-soft": synth_notify_soft,
    "error-low": synth_error_low,
}


def main() -> int:
    total = 0
    for name, fn in SOUNDS.items():
        dest = OUT_DIR / f"{name}.wav"
        sz = _write_wav(dest, fn())
        total += sz
        print(f"[OK] {dest.name:<24} {sz:>6} bytes")
    print(f"Total soundscape footprint: {total / 1024:.1f} KiB ({len(SOUNDS)} cues)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
