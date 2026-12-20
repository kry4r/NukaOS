#!/usr/bin/env python3
"""NukaOS v3.0 Original Signature Soundscape Synthesizer (Pure Stdlib Physical-Modeling DSP).

Acoustic Identity: "Obsidian Resonance x Horological Escapement x Champagne Gold Harmonics"
  - Tuning: D-Lydian Architectural Suspended-9th scale (D4-A4-E5-F#5-A5)
  - Synthesis: Karplus-Strong waveguide metallic pluck, ceramic/glass inharmonic modal
    resonators, horological twin-impulse micro-transients, warm obsidian sub-fundamentals,
    and true stereo Haas early-reflection room diffusion.
  - Output: 48 kHz 16-bit Stereo PCM WAV (21 unique cues) + soundscape-manifest.json.
  - Zero third-party audio samples, 100% deterministic, zero copyright encumbrance.
"""

from __future__ import annotations

import json
import math
from pathlib import Path
import struct
import wave

SR = 48000
ROOT_DIR = Path(__file__).resolve().parent
OUT_DIR = ROOT_DIR / "derived"
MANIFEST_PATH = ROOT_DIR / "soundscape-manifest.json"

StereoBuf = tuple[list[float], list[float]]


def _empty(duration_s: float) -> StereoBuf:
    n = max(1, int(round(SR * duration_s)))
    return [0.0] * n, [0.0] * n


def _mix_pan(buf: StereoBuf, mono: list[float], start_s: float = 0.0, pan: float = 0.0, gain: float = 1.0) -> None:
    """Equal-power pan (-1.0 left .. +1.0 right) into stereo buffer."""
    left, right = buf
    offset = int(round(start_s * SR))
    angle = (max(-1.0, min(1.0, pan)) + 1.0) * (math.pi * 0.25)
    gl = math.cos(angle) * gain
    gr = math.sin(angle) * gain
    n_dst = len(left)
    for i, s in enumerate(mono):
        idx = offset + i
        if 0 <= idx < n_dst:
            left[idx] += s * gl
            right[idx] += s * gr


def _modal_crystal(
    duration_s: float,
    freq: float,
    decay: float,
    amp: float,
    modes: tuple[tuple[float, float, float], ...] = (
        (1.0, 1.0, 1.0),
        (2.0, 0.24, 0.52),
        (2.756, 0.09, 0.28),
        (4.07, 0.035, 0.14),
    ),
    attack_s: float = 0.0022,
    shimmer_hz: float = 0.0,
) -> list[float]:
    """Inharmonic frosted-glass / brushed-gold bar modal resonator."""
    n = max(1, int(round(SR * duration_s)))
    out = [0.0] * n
    two_pi = 2.0 * math.pi
    for i in range(n):
        t = i / SR
        atk = 1.0 - math.exp(-t / max(1e-4, attack_s))
        mod = 1.0 + (0.04 * math.sin(two_pi * shimmer_hz * t) if shimmer_hz > 0.0 else 0.0)
        val = 0.0
        for ratio, weight, rel_decay in modes:
            env = math.exp(-t / max(1e-4, decay * rel_decay))
            val += weight * math.sin(two_pi * freq * ratio * t) * env
        out[i] = amp * atk * mod * val
    return out


def _karplus_gold(
    duration_s: float,
    freq: float,
    damping: float = 0.996,
    brightness: float = 0.55,
    amp: float = 0.30,
    seed: int = 0x4E554B41,
) -> list[float]:
    """Deterministic Karplus-Strong waveguide pluck tuned to metallic gold resonance."""
    n = max(1, int(round(SR * duration_s)))
    delay_len = max(2, int(round(SR / max(40.0, freq))))
    ring = [0.0] * delay_len
    state = seed & 0xFFFFFFFF
    # Smoothly shaped pluck excitation (half-sine + filtered noise impulse)
    prev = 0.0
    for k in range(delay_len):
        state = (1664525 * state + 1013904223) & 0xFFFFFFFF
        rnd = (state / 0xFFFFFFFF) * 2.0 - 1.0
        lp = brightness * rnd + (1.0 - brightness) * prev
        prev = lp
        win = math.sin(math.pi * k / delay_len)
        ring[k] = lp * (0.45 + 0.55 * win)

    out = [0.0] * n
    idx = 0
    for i in range(n):
        nxt = (idx + 1) % delay_len
        sample = ring[idx]
        # Asymmetric low-pass waveguide feedback
        ring[idx] = damping * (brightness * sample + (1.0 - brightness) * ring[nxt])
        env = 1.0 - math.exp(-(i / SR) / 0.0015)
        out[i] = sample * amp * env
        idx = nxt
    return out


def _escapement_tick(
    duration_s: float = 0.045,
    f_start: float = 920.0,
    f_end: float = 340.0,
    body_hz: float = 1650.0,
    amp: float = 0.28,
    seed: int = 0x17A1C0DE,
) -> list[float]:
    """Precision horological damped impulse tick (wood/ceramic/watch jewel feel)."""
    n = max(1, int(round(SR * duration_s)))
    out = [0.0] * n
    state = seed & 0xFFFFFFFF
    lp_prev = 0.0
    two_pi = 2.0 * math.pi
    for i in range(n):
        t = i / SR
        state = (1664525 * state + 1013904223) & 0xFFFFFFFF
        noise = (state / 0xFFFFFFFF) * 2.0 - 1.0
        lp = 0.24 * noise + 0.76 * lp_prev
        lp_prev = lp
        freq = f_end + (f_start - f_end) * math.exp(-t / 0.0055)
        body = math.sin(two_pi * freq * t) * math.exp(-t / 0.009)
        jewel = 0.26 * math.sin(two_pi * body_hz * t) * math.exp(-t / 0.0038)
        air = 0.30 * lp * math.exp(-t / 0.0042)
        out[i] = amp * (body + jewel + air)
    return out


def _obsidian_swell(duration_s: float, freq: float, peak_s: float, amp: float) -> list[float]:
    """Warm matte low-register foundation pad."""
    n = max(1, int(round(SR * duration_s)))
    out = [0.0] * n
    two_pi = 2.0 * math.pi
    for i in range(n):
        t = i / SR
        if t <= peak_s:
            env = 0.5 * (1.0 - math.cos(math.pi * t / max(1e-4, peak_s)))
        else:
            env = math.exp(-(t - peak_s) / max(0.04, (duration_s - peak_s) * 0.42))
        s = math.sin(two_pi * freq * t) + 0.18 * math.sin(two_pi * freq * 2.0 * t)
        out[i] = amp * env * s
    return out


def _stereo_room(buf: StereoBuf, wet: float = 0.16) -> StereoBuf:
    """Decorrelated stereo Haas early-reflection diffuser (airy, never muddy)."""
    left, right = buf
    n = len(left)
    out_l = list(left)
    out_r = list(right)
    taps_l = ((int(SR * 0.011), 0.42), (int(SR * 0.021), 0.28), (int(SR * 0.037), 0.16))
    taps_r = ((int(SR * 0.014), 0.40), (int(SR * 0.026), 0.26), (int(SR * 0.043), 0.15))
    for d, g in taps_l:
        for i in range(d, n):
            out_l[i] += (left[i - d] * 0.72 + right[i - d] * 0.28) * g * wet
    for d, g in taps_r:
        for i in range(d, n):
            out_r[i] += (right[i - d] * 0.72 + left[i - d] * 0.28) * g * wet
    return out_l, out_r


def _write_stereo_wav(path: Path, buf: StereoBuf) -> int:
    path.parent.mkdir(parents=True, exist_ok=True)
    left, right = buf
    n = len(left)
    fade_in = min(int(SR * 0.002), n // 6)
    fade_out = min(int(SR * 0.008), n // 4)
    pcm = bytearray(n * 4)
    for i in range(n):
        w = 1.0
        if i < fade_in:
            w = i / max(1, fade_in)
        elif i >= n - fade_out:
            w = (n - 1 - i) / max(1, fade_out)
        vl = math.tanh(left[i] * w)
        vr = math.tanh(right[i] * w)
        il = max(-32767, min(32767, int(round(vl * 32767.0))))
        ir = max(-32767, min(32767, int(round(vr * 32767.0))))
        struct.pack_into("<hh", pcm, i * 4, il, ir)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(bytes(pcm))
    return path.stat().st_size


# ===================== 21 SIGNATURE NUKAOS CUES =====================


def synth_boot_chime() -> StereoBuf:
    """Signature NukaOS startup chord: obsidian sub-swell + D-Lydian champagne arpeggio."""
    buf = _empty(0.95)
    _mix_pan(buf, _obsidian_swell(0.92, 146.83, 0.14, 0.26), 0.00, 0.0)
    _mix_pan(buf, _karplus_gold(0.70, 293.66, 0.9965, 0.48, 0.24, seed=0x101), 0.02, -0.22)
    _mix_pan(buf, _modal_crystal(0.72, 440.00, 0.22, 0.20, shimmer_hz=5.5), 0.10, 0.18)
    _mix_pan(buf, _modal_crystal(0.70, 659.25, 0.24, 0.18, shimmer_hz=6.2), 0.18, -0.14)
    _mix_pan(buf, _modal_crystal(0.66, 739.99, 0.26, 0.16), 0.27, 0.24)
    _mix_pan(buf, _modal_crystal(0.55, 1174.66, 0.18, 0.09), 0.34, 0.0)
    return _stereo_room(buf, wet=0.24)


def synth_login_unlock() -> StereoBuf:
    """Horological latch release + luminous D5-F#5-A5 bloom."""
    buf = _empty(0.46)
    _mix_pan(buf, _escapement_tick(0.036, 1120.0, 420.0, 2200.0, 0.18, seed=0x201), 0.00, -0.10)
    _mix_pan(buf, _karplus_gold(0.36, 587.33, 0.995, 0.54, 0.20, seed=0x202), 0.030, -0.15)
    _mix_pan(buf, _modal_crystal(0.36, 739.99, 0.12, 0.22), 0.085, 0.18)
    _mix_pan(buf, _modal_crystal(0.32, 880.00, 0.13, 0.16), 0.140, 0.0)
    return _stereo_room(buf, wet=0.18)


def synth_screen_lock() -> StereoBuf:
    """Descending velvet obsidian seal (A4 -> D4 + micro latch)."""
    buf = _empty(0.32)
    _mix_pan(buf, _modal_crystal(0.24, 440.00, 0.08, 0.20), 0.00, 0.12)
    _mix_pan(buf, _modal_crystal(0.26, 293.66, 0.11, 0.24), 0.065, -0.12)
    _mix_pan(buf, _escapement_tick(0.038, 620.0, 220.0, 980.0, 0.20, seed=0x205), 0.095, 0.0)
    return _stereo_room(buf, wet=0.14)


def synth_notify_soft() -> StereoBuf:
    """Signature NukaOS gentle notification: frosted-glass D5 -> A5 velvet shimmer."""
    buf = _empty(0.26)
    _mix_pan(buf, _karplus_gold(0.20, 587.33, 0.993, 0.42, 0.18, seed=0x301), 0.00, -0.14)
    _mix_pan(buf, _modal_crystal(0.22, 880.00, 0.072, 0.20), 0.038, 0.16)
    return _stereo_room(buf, wet=0.16)


def synth_notify_important() -> StereoBuf:
    """Elevated champagne three-note Lydian alert (D5 -> F#5 -> A5)."""
    buf = _empty(0.42)
    _mix_pan(buf, _modal_crystal(0.28, 587.33, 0.095, 0.22), 0.00, -0.20)
    _mix_pan(buf, _modal_crystal(0.28, 739.99, 0.105, 0.24), 0.072, 0.18)
    _mix_pan(buf, _modal_crystal(0.30, 880.00, 0.130, 0.26), 0.144, 0.0)
    _mix_pan(buf, _karplus_gold(0.24, 1174.66, 0.992, 0.50, 0.11, seed=0x302), 0.150, 0.08)
    return _stereo_room(buf, wet=0.20)


def synth_notify_chat() -> StereoBuf:
    """Crisp intimate porcelain droplet (E5 + subtle pitch lift)."""
    buf = _empty(0.16)
    n = int(SR * 0.14)
    drop = [
        0.24 * math.sin(2.0 * math.pi * (620.0 + 180.0 * (1.0 - math.exp(-(i / SR) / 0.020))) * (i / SR))
        * math.exp(-(i / SR) / 0.036)
        * (1.0 - math.exp(-(i / SR) / 0.002))
        for i in range(n)
    ]
    _mix_pan(buf, drop, 0.00, 0.08)
    _mix_pan(buf, _modal_crystal(0.14, 1318.51, 0.038, 0.09), 0.014, -0.10)
    return _stereo_room(buf, wet=0.12)


def synth_mail_arrive() -> StereoBuf:
    """Tactile vellum envelope whisper + refined D5-E5 glass chime."""
    buf = _empty(0.34)
    _mix_pan(buf, _escapement_tick(0.032, 1350.0, 620.0, 2400.0, 0.12, seed=0x401), 0.00, -0.18)
    _mix_pan(buf, _modal_crystal(0.26, 587.33, 0.088, 0.23), 0.022, -0.12)
    _mix_pan(buf, _modal_crystal(0.26, 659.25, 0.105, 0.19), 0.088, 0.16)
    return _stereo_room(buf, wet=0.17)


def synth_ai_done() -> StereoBuf:
    """Luminous ascending champagne major-ninth completion flourish (A4 -> E5 -> B5)."""
    buf = _empty(0.42)
    _mix_pan(buf, _karplus_gold(0.32, 440.00, 0.995, 0.50, 0.20, seed=0x501), 0.00, -0.22)
    _mix_pan(buf, _modal_crystal(0.32, 659.25, 0.120, 0.24), 0.068, 0.16)
    _mix_pan(buf, _modal_crystal(0.30, 987.77, 0.125, 0.18, shimmer_hz=7.0), 0.132, -0.06)
    return _stereo_room(buf, wet=0.22)


def synth_approval_prompt() -> StereoBuf:
    """Authoritative calm double amber horological pulse (G4 -> B4)."""
    buf = _empty(0.30)
    _mix_pan(buf, _escapement_tick(0.028, 780.0, 320.0, 1480.0, 0.14, seed=0x601), 0.00, 0.0)
    _mix_pan(buf, _modal_crystal(0.20, 392.00, 0.062, 0.27), 0.004, -0.14)
    _mix_pan(buf, _modal_crystal(0.22, 493.88, 0.090, 0.29), 0.082, 0.14)
    return _stereo_room(buf, wet=0.14)


def synth_error_low() -> StereoBuf:
    """Grounded damped obsidian descending fifth (F3 -> C3, firm yet never harsh)."""
    buf = _empty(0.32)
    _mix_pan(buf, _obsidian_swell(0.18, 174.61, 0.018, 0.30), 0.00, -0.10)
    _mix_pan(buf, _modal_crystal(0.18, 174.61, 0.068, 0.20), 0.00, -0.10)
    _mix_pan(buf, _obsidian_swell(0.22, 130.81, 0.022, 0.32), 0.084, 0.10)
    _mix_pan(buf, _modal_crystal(0.22, 130.81, 0.090, 0.18), 0.084, 0.10)
    return _stereo_room(buf, wet=0.11)


def synth_workspace_switch() -> StereoBuf:
    """42ms ultra-crisp horological escapement micro-tick."""
    buf = _empty(0.048)
    _mix_pan(buf, _escapement_tick(0.044, 520.0, 230.0, 1280.0, 0.24, seed=0x701), 0.00, 0.0)
    return buf


def synth_dock_click() -> StereoBuf:
    """34ms tactile matte ceramic micro-detent for Dock launch."""
    buf = _empty(0.042)
    _mix_pan(buf, _escapement_tick(0.036, 760.0, 310.0, 1920.0, 0.22, seed=0x702), 0.00, 0.0)
    _mix_pan(buf, _modal_crystal(0.036, 880.0, 0.012, 0.08), 0.002, 0.05)
    return buf


def synth_island_expand() -> StereoBuf:
    """95ms silky upward frosted-glass swell for Dynamic Media Island expansion."""
    buf = _empty(0.115)
    n = int(SR * 0.095)
    sweep = [
        0.18 * math.sin(2.0 * math.pi * (380.0 + 360.0 * (1.0 - math.exp(-(i / SR) / 0.028))) * (i / SR))
        * math.exp(-(i / SR) / 0.036)
        * (1.0 - math.exp(-(i / SR) / 0.005))
        for i in range(n)
    ]
    _mix_pan(buf, sweep, 0.00, -0.06)
    _mix_pan(buf, _modal_crystal(0.095, 739.99, 0.032, 0.11), 0.018, 0.12)
    return _stereo_room(buf, wet=0.12)


def synth_island_collapse() -> StereoBuf:
    """82ms silky downward frosted-glass settle for Media Island collapse."""
    buf = _empty(0.095)
    n = int(SR * 0.080)
    sweep = [
        0.16 * math.sin(2.0 * math.pi * (580.0 - 240.0 * (1.0 - math.exp(-(i / SR) / 0.024))) * (i / SR))
        * math.exp(-(i / SR) / 0.028)
        * (1.0 - math.exp(-(i / SR) / 0.004))
        for i in range(n)
    ]
    _mix_pan(buf, sweep, 0.00, 0.06)
    return _stereo_room(buf, wet=0.10)


def synth_screenshot_shutter() -> StereoBuf:
    """96ms Leica-inspired precision two-stage damped leaf shutter."""
    buf = _empty(0.105)
    _mix_pan(buf, _escapement_tick(0.042, 1680.0, 640.0, 2900.0, 0.34, seed=0x801), 0.000, -0.14)
    _mix_pan(buf, _escapement_tick(0.056, 1080.0, 390.0, 1780.0, 0.28, seed=0x802), 0.034, 0.14)
    return _stereo_room(buf, wet=0.08)


def synth_record_start() -> StereoBuf:
    """Precision double ascending studio cue (E5 -> A5)."""
    buf = _empty(0.24)
    _mix_pan(buf, _modal_crystal(0.14, 659.25, 0.045, 0.24), 0.000, -0.12)
    _mix_pan(buf, _modal_crystal(0.16, 880.00, 0.062, 0.26), 0.064, 0.12)
    return _stereo_room(buf, wet=0.12)


def synth_record_stop() -> StereoBuf:
    """Calm descending studio stop cue (A5 -> D5)."""
    buf = _empty(0.24)
    _mix_pan(buf, _modal_crystal(0.14, 880.00, 0.045, 0.22), 0.000, 0.12)
    _mix_pan(buf, _modal_crystal(0.16, 587.33, 0.068, 0.24), 0.064, -0.12)
    return _stereo_room(buf, wet=0.12)


def synth_device_connect() -> StereoBuf:
    """Clean upward two-note metallic link (D4 -> A4)."""
    buf = _empty(0.22)
    _mix_pan(buf, _karplus_gold(0.15, 293.66, 0.992, 0.50, 0.22, seed=0x901), 0.000, -0.14)
    _mix_pan(buf, _modal_crystal(0.16, 440.00, 0.058, 0.22), 0.056, 0.14)
    return _stereo_room(buf, wet=0.14)


def synth_device_disconnect() -> StereoBuf:
    """Clean downward two-note unlink (A4 -> D4)."""
    buf = _empty(0.22)
    _mix_pan(buf, _modal_crystal(0.14, 440.00, 0.050, 0.20), 0.000, 0.14)
    _mix_pan(buf, _karplus_gold(0.16, 293.66, 0.991, 0.45, 0.22, seed=0x902), 0.056, -0.14)
    return _stereo_room(buf, wet=0.14)


def synth_kanban_complete() -> StereoBuf:
    """Satisfying crisp gold-check harmonic snap (F#5 -> A5 + jewel click)."""
    buf = _empty(0.26)
    _mix_pan(buf, _escapement_tick(0.028, 1200.0, 520.0, 2300.0, 0.14, seed=0xA01), 0.000, 0.0)
    _mix_pan(buf, _modal_crystal(0.18, 739.99, 0.055, 0.20), 0.008, -0.12)
    _mix_pan(buf, _modal_crystal(0.20, 880.00, 0.080, 0.24), 0.054, 0.14)
    return _stereo_room(buf, wet=0.16)


def synth_probe_alert() -> StereoBuf:
    """Server telemetry threshold alert: twin muted sonar ping (B4 -> E4)."""
    buf = _empty(0.36)
    _mix_pan(buf, _modal_crystal(0.22, 493.88, 0.070, 0.25), 0.000, -0.18)
    _mix_pan(buf, _modal_crystal(0.24, 329.63, 0.095, 0.26), 0.105, 0.18)
    return _stereo_room(buf, wet=0.18)


CUES: list[tuple[str, str, str, str, object]] = [
    ("boot-chime", "system", "System Startup", "系统启动和弦", synth_boot_chime),
    ("login-unlock", "system", "Session Unlock", "登录解锁", synth_login_unlock),
    ("screen-lock", "system", "Screen Lock", "锁屏", synth_screen_lock),
    ("device-connect", "system", "Device Connected", "外设接入", synth_device_connect),
    ("device-disconnect", "system", "Device Removed", "外设移除", synth_device_disconnect),
    ("notify-soft", "notification", "Notification", "常规通知", synth_notify_soft),
    ("notify-important", "notification", "Important Alert", "重要提醒", synth_notify_important),
    ("notify-chat", "notification", "Message", "即时消息", synth_notify_chat),
    ("mail-arrive", "notification", "Mail Arrived", "新邮件到达", synth_mail_arrive),
    ("probe-alert", "notification", "Server Probe Alert", "服务器探针告警", synth_probe_alert),
    ("kanban-complete", "notification", "Task Completed", "看板任务完成", synth_kanban_complete),
    ("ai-done", "ai", "AI Task Complete", "AI 任务完成", synth_ai_done),
    ("approval-prompt", "ai", "Approval Prompt", "权限审批提示", synth_approval_prompt),
    ("error-low", "ai", "System Warning", "系统异常提示", synth_error_low),
    ("workspace-switch", "interaction", "Workspace Tick", "切换工作区", synth_workspace_switch),
    ("dock-click", "interaction", "Dock Detent", "Dock 启动微叩", synth_dock_click),
    ("island-expand", "interaction", "Island Expand", "中岛展开", synth_island_expand),
    ("island-collapse", "interaction", "Island Collapse", "中岛收起", synth_island_collapse),
    ("screenshot-shutter", "capture", "Shutter", "截图快门", synth_screenshot_shutter),
    ("record-start", "capture", "Record Start", "开始录屏", synth_record_start),
    ("record-stop", "capture", "Record Stop", "停止录屏", synth_record_stop),
]


def main() -> int:
    total = 0
    manifest_cues = []
    for cue_id, category, label_en, label_zh, fn in CUES:
        buf = fn()
        dest = OUT_DIR / f"{cue_id}.wav"
        sz = _write_stereo_wav(dest, buf)
        dur_ms = int(round(len(buf[0]) * 1000.0 / SR))
        total += sz
        manifest_cues.append(
            {
                "id": cue_id,
                "category": category,
                "label_en": label_en,
                "label_zh": label_zh,
                "file": f"{cue_id}.wav",
                "duration_ms": dur_ms,
                "size_bytes": sz,
            }
        )
        print(f"[OK] {dest.name:<24} {dur_ms:>4}ms  {sz:>7} bytes")

    manifest = {
        "schema_version": 1,
        "pack_id": "nuka-obsidian-horology",
        "name": "NukaOS Obsidian & Horology",
        "sample_rate": SR,
        "channels": 2,
        "cues": manifest_cues,
    }
    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    print(f"Total soundscape footprint: {total / 1024:.1f} KiB ({len(CUES)} stereo cues)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
