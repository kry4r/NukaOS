#!/usr/bin/env python3
"""Render offscreen 1280x720 PNG previews of NukaOS System Settings QML views.

Exercises the exact `QT_QPA_PLATFORM=offscreen` + `QT_QUICK_BACKEND=software`
rasterizer with zero QML warnings, tests real `nuka-proxy import-yaml` against
a clean sanitized synthetic Clash YAML in an isolated temp directory, verifies
Hyprland Lua + Theme/Wallpaper + Language/Region/Fcitx5 persistence, and outputs:
  - docs/design/desktop/renders/render-settings-proxy.png
  - docs/design/desktop/renders/render-settings-ai.png
  - docs/design/desktop/renders/render-settings-appearance.png
  - docs/design/desktop/renders/render-settings-displays.png
  - docs/design/desktop/renders/render-settings-audio.png
  - docs/design/desktop/renders/render-settings-keybindings.png
  - docs/design/desktop/renders/render-settings-input.png
  - docs/design/desktop/renders/render-settings-language.png
  - docs/design/desktop/renders/render-settings-system.png
  - docs/design/desktop/renders/render-settings-appearance-light.png
  - docs/design/desktop/renders/render-settings-language-zh-light.png
  - docs/design/desktop/renders/render-settings-proxy-light.png
"""

from __future__ import annotations

import importlib.util
import json
import os
from pathlib import Path
import sys
import tempfile

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")
os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
if os.name == "nt":
    os.environ.setdefault("QT_QPA_FONTDIR", r"C:\Windows\Fonts")

from PySide6.QtCore import QEventLoop, QTimer, QUrl  # noqa: E402
from PySide6.QtGui import QFont, QGuiApplication  # noqa: E402
from PySide6.QtQml import QQmlApplicationEngine  # noqa: E402
from PySide6.QtQuick import QQuickWindow  # noqa: E402

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent

SYNTHETIC_CLASH_YAML = """\
mixed-port: 7890
proxies:
  - { name: "剩余流量：120GB", type: ss, server: 198.51.100.1, port: 443, cipher: aes-128-gcm, password: "demo" }
  - { name: "HK-IEPL-01", type: vless, server: hk.example.invalid, port: 443, uuid: "00000000-0000-0000-0000-000000000001", tls: true }
  - name: "JP-Tokyo-02"
    type: hysteria2
    server: jp.example.invalid
    port: 8443
    password: "demo-hy2-password"
    sni: "jp.example.invalid"
  - name: "SG-BGP-01"
    type: trojan
    server: sg.example.invalid
    port: 443
    password: "demo-trojan-password"
  - { name: "US-West-01", type: vless, server: us.example.invalid, port: 443, uuid: "00000000-0000-0000-0000-000000000002", tls: true }
  - { name: "KR-Seoul-01", type: ss, server: kr.example.invalid, port: 443, cipher: aes-256-gcm, password: "demo-ss-password" }
  - { name: "TW-Taipei-01", type: trojan, server: tw.example.invalid, port: 443, password: "demo-tw-password" }
proxy-groups:
  - name: "Proxy"
    type: select
    proxies:
      - HK-IEPL-01
      - JP-Tokyo-02
      - SG-BGP-01
      - US-West-01
      - KR-Seoul-01
      - TW-Taipei-01
      - DIRECT
      - Auto-Fastest
  - name: "Auto-Fastest"
    type: url-test
    url: https://www.gstatic.com/generate_204
    interval: 300
    proxies:
      - HK-IEPL-01
      - JP-Tokyo-02
      - SG-BGP-01
      - KR-Seoul-01
      - TW-Taipei-01
  - name: "Streaming"
    type: select
    proxies:
      - SG-BGP-01
      - JP-Tokyo-02
      - TW-Taipei-01
      - US-West-01
      - Proxy
  - name: "Gaming"
    type: select
    proxies:
      - KR-Seoul-01
      - JP-Tokyo-02
      - HK-IEPL-01
      - DIRECT
  - name: "Fallback"
    type: select
    proxies:
      - Proxy
      - Auto-Fastest
      - DIRECT
rules:
  - DOMAIN-SUFFIX,steampowered.com,Gaming
  - DOMAIN-SUFFIX,netflix.com,Streaming
  - DOMAIN-SUFFIX,github.com,Proxy
  - GEOIP,CN,DIRECT
  - MATCH,Fallback
"""


def _load_gui_module():
    spec = importlib.util.spec_from_file_location("nuka_settings_gui", SCRIPT_DIR / "nuka-settings-gui.py")
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _seed_isolated_proxy_preview(bridge, tmp_dir: Path) -> None:
    """Import a clean sanitized synthetic Clash YAML via real `nuka-proxy` into `tmp_dir`."""
    yaml_path = tmp_dir / "Airport-Main.yaml"
    yaml_path.write_text(SYNTHETIC_CLASH_YAML, encoding="utf-8", newline="\n")

    imported_ok = bridge.importClashYaml(str(yaml_path), "Airport-Main.yaml", False)
    if not imported_ok:
        raise RuntimeError(f"Real nuka-proxy importClashYaml failed: {bridge.toastMessage}")

    group_names = [g["name"] for g in bridge.proxyGroups]
    expected_groups = ["Proxy", "Auto-Fastest", "Streaming", "Gaming", "Fallback"]
    if group_names != expected_groups:
        raise RuntimeError(f"Expected YAML proxy groups {expected_groups}, got {group_names}")

    node_values = {n["value"] for n in bridge.availableNodes}
    expected = {"HK-IEPL-01", "JP-Tokyo-02", "SG-BGP-01", "US-West-01", "KR-Seoul-01", "TW-Taipei-01"}
    missing = expected - node_values
    if missing:
        raise RuntimeError(f"Expected compiled Clash nodes missing from availableNodes: {sorted(missing)}")

    # Mark core running in preview & select realistic nodes per YAML group
    bridge._state["proxy"]["connected"] = True
    bridge.setActiveProxyGroup("Proxy")
    bridge.setGroupSelection("Proxy", "HK-IEPL-01")
    bridge.setGroupSelection("Auto-Fastest", "JP-Tokyo-02")
    bridge.setGroupSelection("Streaming", "SG-BGP-01")
    bridge.setGroupSelection("Gaming", "KR-Seoul-01")
    bridge.setGroupSelection("Fallback", "Proxy")
    bridge.testProxyLatency()
    bridge.addCustomRule("IP-CIDR", "100.64.0.0/10", "DIRECT")
    bridge.clearToast()

    print(
        f"[OK] Real nuka-proxy imported {len(bridge.localProfiles)} profile(s), "
        f"{len(group_names)} YAML groups, {len(expected)} nodes verified"
    )


def _verify_hypr_lua_persistence(gui_mod, tmp_dir: Path) -> None:
    """Verify Hyprland Lua, Theme/Wallpaper, and Language/Region/Fcitx5 persistence in an isolated temp home."""
    iso_home = tmp_dir / "iso-home"
    overrides = iso_home / ".config" / "hypr" / "user-overrides.lua"
    overrides.parent.mkdir(parents=True, exist_ok=True)
    overrides.write_text("-- Personal custom line\nlocal my_note = true\n", encoding="utf-8", newline="\n")

    nuka_cfg = iso_home / ".config" / "nuka"
    nuka_cfg.mkdir(parents=True, exist_ok=True)
    (nuka_cfg / "theme-state.toml").write_text('mode = "dark"\n', encoding="utf-8", newline="\n")

    iso_bridge = gui_mod.SettingsBridge(preview_mode=True, home_dir=iso_home)
    iso_bridge.saveKeybind(
        "",
        "Launchers & Apps",
        "Browser (Firefox)",
        "SUPER + SHIFT",
        "B",
        "exec",
        "firefox",
    )
    iso_bridge.updateInput("kb_layout", "de")
    iso_bridge.updateInput("repeat_rate", "45")
    iso_bridge.updateInput("natural_scroll", "false")
    iso_bridge.applyInputSettings()
    iso_bridge.updateDisplay("transform", "1")
    iso_bridge.updateDisplay("scale", "1.25")
    iso_bridge.updateDisplay("cm", "wide")
    iso_bridge.updateDisplay("bitdepth", "10")
    iso_bridge.updateDisplay("sdrbrightness", "1.15")
    iso_bridge.updateDisplay("sdrsaturation", "1.10")

    lua_txt = overrides.read_text(encoding="utf-8")
    assert "local my_note = true" in lua_txt, "User custom Lua outside managed blocks was lost"
    assert "-- NUKA-SETTINGS-KEYBINDS-START" in lua_txt, "Missing keybinds start marker"
    assert 'hl.bind("SUPER + SHIFT + B", hl.dsp.exec_cmd("firefox"))' in lua_txt, "Invalid keybind Lua syntax"
    assert "-- NUKA-SETTINGS-INPUT-START" in lua_txt, "Missing input start marker"
    assert 'kb_layout     = "de"' in lua_txt, "Missing input kb_layout override"
    assert "repeat_rate   = 45" in lua_txt, "Missing input repeat_rate override"
    assert "natural_scroll       = false" in lua_txt, "Missing natural_scroll override"

    parsed_kb = gui_mod._parse_keybind_overrides(lua_txt, gui_mod._default_keybindings())
    assert any(k["combo"] == "SUPER + SHIFT + B" and k["is_custom"] for k in parsed_kb), "Keybind round-trip failed"
    parsed_inp = gui_mod._parse_input_overrides(lua_txt, gui_mod._default_input_state())
    assert parsed_inp["kb_layout"] == "de" and parsed_inp["repeat_rate"] == 45 and not parsed_inp["natural_scroll"]

    mon_lua = (iso_home / ".config" / "hypr" / "generated" / "monitors.lua").read_text(encoding="utf-8")
    assert "hl.monitor({" in mon_lua, "monitors.lua missing hl.monitor"
    assert "scale         = 1.25" in mon_lua, "monitors.lua missing scale"
    assert "transform     = 1" in mon_lua, "monitors.lua missing transform"
    assert "bitdepth      = 10" in mon_lua, "monitors.lua missing bitdepth"
    assert 'cm            = "wide"' in mon_lua, "monitors.lua missing cm"
    assert "sdrbrightness = 1.15" in mon_lua, "monitors.lua missing sdrbrightness"
    assert "sdrsaturation = 1.10" in mon_lua, "monitors.lua missing sdrsaturation"

    parsed_mon = gui_mod._parse_monitors_lua(mon_lua)
    assert "eDP-1" in parsed_mon, "Monitor round-trip missing eDP-1"
    mon_e = parsed_mon["eDP-1"]
    assert mon_e["scale"] == "1.25" and mon_e["transform"] == "1", f"Monitor geometry round-trip failed: {mon_e}"
    assert mon_e["bitdepth"] == 10 and mon_e["cm"] == "wide", f"Monitor color round-trip failed: {mon_e}"
    assert mon_e["sdrbrightness"] == 1.15 and mon_e["sdrsaturation"] == 1.10, f"Monitor SDR round-trip failed: {mon_e}"

    # Verify ICC profile import -> ~/.local/share/icc + ~/.config/nuka/display-color.json -> reset
    sample_icc = tmp_dir / "DisplayP3-D65.icc"
    sample_icc.write_bytes(b"ICCPROFILE-TEST-HEADER")
    assert iso_bridge.importIccProfile(str(sample_icc)), "importIccProfile failed"
    copied_icc = iso_home / ".local" / "share" / "icc" / "DisplayP3-D65.icc"
    assert copied_icc.is_file(), "Imported ICC file was not copied to ~/.local/share/icc"
    color_cfg = iso_home / ".config" / "nuka" / "display-color.json"
    assert color_cfg.is_file(), "display-color.json was not written"
    assert "DisplayP3-D65.icc" in color_cfg.read_text(encoding="utf-8"), "display-color.json missing ICC mapping"
    assert iso_bridge.displaysState["icc_display"] == "DisplayP3-D65.icc", "displaysState icc_display mismatch"
    assert iso_bridge.displaysState["has_custom_icc"] is True, "has_custom_icc should be True"

    iso_bridge.resetIccProfile()
    assert iso_bridge.displaysState["icc_display"] == "Default", "ICC reset did not restore Default"
    assert iso_bridge.displaysState["has_custom_icc"] is False, "has_custom_icc should be False after reset"

    # Reset keybindings should cleanly clear keybinds block while preserving input & personal Lua
    iso_bridge.resetKeybindings()
    lua_after_reset = overrides.read_text(encoding="utf-8")
    assert "-- NUKA-SETTINGS-KEYBINDS-START" not in lua_after_reset, "Keybinds block not removed on reset"
    assert "-- NUKA-SETTINGS-INPUT-START" in lua_after_reset, "Input block unexpectedly lost on keybind reset"
    assert "local my_note = true" in lua_after_reset, "User custom Lua lost on keybind reset"

    # Verify live theme reactivity via gpui-theme.json + QFileSystemWatcher + light icon recolor
    assert iso_bridge.isDark is True, "Expected initial dark theme"
    gpui_json = nuka_cfg / "gpui-theme.json"
    gpui_json.write_text(
        json.dumps({"mode": "light", "is_dark": False, "colors": {"gold_primary": "#9C7614"}}),
        encoding="utf-8",
        newline="\n",
    )
    loop = QEventLoop()
    QTimer.singleShot(180, loop.quit)
    loop.exec()
    assert iso_bridge.isDark is False, "QFileSystemWatcher failed to flip theme to Alabaster Light live"
    assert iso_bridge.goldPrimary == "#9C7614", f"Expected #9C7614 light gold, got {iso_bridge.goldPrimary}"
    light_globe_url = iso_bridge.iconUrl("globe")
    assert light_globe_url.startswith("file:") and "globe.svg" in light_globe_url, "Light globe icon missing"
    light_svg_txt = Path(QUrl(light_globe_url).toLocalFile()).read_text(encoding="utf-8")
    assert "#545464" in light_svg_txt, "Light SVG icon was not recolored for Alabaster Light"

    # Verify Desktop Wallpaper persistence (~/.config/nuka/wallpaper.json)
    sample_wp = tmp_dir / "custom-wall.jpg"
    sample_wp.write_bytes(b"\xff\xd8\xff\xe0TESTJPEG")
    assert iso_bridge.setCustomWallpaper(str(sample_wp)), "setCustomWallpaper failed"
    wp_cfg = json.loads((nuka_cfg / "wallpaper.json").read_text(encoding="utf-8"))
    assert wp_cfg["mode"] == "custom" and wp_cfg["custom_path"].endswith("custom-wall.jpg"), f"Bad wallpaper.json: {wp_cfg}"
    iso_bridge.resetWallpaper()
    wp_cfg_reset = json.loads((nuka_cfg / "wallpaper.json").read_text(encoding="utf-8"))
    assert wp_cfg_reset["mode"] == "default" and wp_cfg_reset["custom_path"] == "", "Wallpaper reset failed"

    # Verify Language & Region + Quickshell clock + Fcitx5 profile persistence
    iso_bridge.applyLanguage("zh_CN.UTF-8")
    assert iso_bridge.uiLang == "zh_CN.UTF-8", "uiLang did not switch live"
    assert iso_bridge.t("nav.language") == "语言与地区", "zh_CN translation mismatch"
    assert any(m["id"] == "language" and m["title"] == "语言与地区" for m in iso_bridge.filteredModules)
    loc_json = json.loads((nuka_cfg / "locale.json").read_text(encoding="utf-8"))
    assert loc_json["lang"] == "zh_CN.UTF-8" and loc_json["clock_24h"] is True
    env_conf = (iso_home / ".config" / "environment.d" / "10-nuka-locale.conf").read_text(encoding="utf-8")
    assert "LANG=zh_CN.UTF-8\n" in env_conf and "LC_MESSAGES=zh_CN.UTF-8\n" in env_conf and "LANGUAGE=zh_CN:zh\n" in env_conf

    iso_bridge.setClock24h(False)
    qs_cfg = json.loads((iso_home / ".config" / "quickshell" / "nuka" / "shell-config.json").read_text(encoding="utf-8"))
    assert "hh:mm AP" in qs_cfg["clockFormat"], f"Unexpected 12h clockFormat: {qs_cfg}"
    iso_bridge.setClock24h(True)
    qs_cfg_24 = json.loads((iso_home / ".config" / "quickshell" / "nuka" / "shell-config.json").read_text(encoding="utf-8"))
    assert "HH:mm" in qs_cfg_24["clockFormat"], f"Unexpected 24h clockFormat: {qs_cfg_24}"

    iso_bridge.toggleFcitx5Im("mozc", True)
    iso_bridge.toggleFcitx5Im("pinyin", False)
    fcitx_txt = (iso_home / ".config" / "fcitx5" / "profile").read_text(encoding="utf-8")
    parsed_ims = gui_mod._parse_fcitx5_profile(fcitx_txt)
    assert parsed_ims == ["keyboard-us", "rime", "mozc"], f"Unexpected fcitx5 profile round-trip: {parsed_ims}"
    ime_rows = iso_bridge.languageState["ime_rows"]
    assert [r["glyph"] for r in ime_rows] == ["EN", "拼", "韵", "あ", "한"], f"Unexpected IME glyphs: {ime_rows}"
    assert ime_rows[0]["label"] == "美式英语" and ime_rows[1]["label"] == "简体拼音", f"Unexpected ZH IME labels: {ime_rows}"

    # Verify dynamic YAML group selection + latency cards (zero hardcoded AI groups)
    iso_bridge.setActiveProxyGroup("Proxy")
    iso_bridge.setGroupSelection("Proxy", "JP-Tokyo-02")
    assert any(c["value"] == "JP-Tokyo-02" and c["selected"] for c in iso_bridge.activeGroupCards)

    # Verify Appearance & Quickshell persistence (theme-overrides.toml + shell-config.json)
    iso_bridge.setWindowOpacity(92)
    iso_bridge.setCornerRadius(16)
    iso_bridge.setProxyCapsuleEnabled(False)
    ov_txt = (nuka_cfg / "theme-overrides.toml").read_text(encoding="utf-8")
    assert "panel_opacity = 0.92" in ov_txt and "radius_lg = 16" in ov_txt, f"Bad theme-overrides.toml: {ov_txt}"
    qs_cap = json.loads((iso_home / ".config" / "quickshell" / "nuka" / "shell-config.json").read_text(encoding="utf-8"))
    assert qs_cap["showProxyCapsule"] is False, f"Proxy capsule not persisted: {qs_cap}"
    iso_bridge.setProxyCapsuleEnabled(True)

    # Verify Soundscape persistence (~/.config/nuka/soundscape.json)
    iso_bridge.updateAudio("soundscape_enabled", "false")
    iso_bridge.updateAudio("soundscape_volume", "60")
    sc_cfg = json.loads((nuka_cfg / "soundscape.json").read_text(encoding="utf-8"))
    assert sc_cfg["enabled"] is False and abs(sc_cfg["volume"] - 0.60) < 0.01, f"Bad soundscape.json: {sc_cfg}"
    iso_bridge.updateAudio("soundscape_enabled", "true")
    iso_bridge.updateAudio("soundscape_volume", "75")

    # Verify Dynamic Scheduler persistence (~/.config/nuka/scheduler.toml + schedd-state.json)
    iso_bridge.updatePower("scheduler_enabled", "false")
    iso_bridge.updatePower("sched_ext", "scx_lavd")
    sched_toml = (nuka_cfg / "scheduler.toml").read_text(encoding="utf-8")
    assert "enabled = false" in sched_toml and 'sched_ext_override = "scx_lavd"' in sched_toml, f"Bad scheduler.toml: {sched_toml}"
    iso_bridge.updatePower("scheduler_enabled", "true")
    sched_state_file = iso_home / ".local" / "state" / "nuka" / "schedd-state.json"
    sched_state_file.parent.mkdir(parents=True, exist_ok=True)
    sched_state_file.write_text(json.dumps({"active_profile": "local-llm", "enabled": True}), encoding="utf-8", newline="\n")
    iso_bridge._load_scheduler_config()
    assert iso_bridge.powerState["scheduler_strategy"] == "Local LLM", f"Bad sched strategy: {iso_bridge.powerState}"

    # Verify Vault & Keys persistence (vault-index.json + ~/.ssh/*.pub scan)
    ssh_dir = iso_home / ".ssh"
    ssh_dir.mkdir(parents=True, exist_ok=True)
    (ssh_dir / "id_ed25519.pub").write_text(
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAITestKeyNukaOS test@nuka\n",
        encoding="utf-8",
        newline="\n",
    )
    iso_bridge.addVaultSecret("nuka-ai-hub", "test-key", "Test Provider Key", "sk-test-123456")
    iso_bridge.addVaultSecret("nuka-mail", "work-imap", "Work Mail", "app-pass-xyz")
    v_state = iso_bridge.vaultState
    assert any(k["key"] == "test-key" for k in v_state["ai_keys"]), f"Vault AI key missing: {v_state}"
    assert any(k["key"] == "work-imap" for k in v_state["mail_creds"]), f"Vault mail cred missing: {v_state}"
    assert any(k["name"] == "id_ed25519" and k["type_badge"] == "ED25519" for k in v_state["ssh_keys"]), f"SSH key scan failed: {v_state}"
    iso_bridge.deleteVaultSecret("nuka-ai-hub", "test-key")
    assert not any(k["key"] == "test-key" for k in iso_bridge.vaultState["ai_keys"]), "Vault delete failed"

    # Real Freedesktop XDG mimeapps.list read/write & custom association persistence
    iso_bridge.setDefaultCategoryApp("video", "nuka-player.desktop")
    iso_bridge.addCustomAssociation(".ass", "nuka-player.desktop")
    mimeapps_file = iso_home / ".config" / "mimeapps.list"
    assert mimeapps_file.is_file(), "mimeapps.list was not written"
    mime_text = mimeapps_file.read_text(encoding="utf-8")
    assert "video/x-matroska=nuka-player.desktop" in mime_text, "Video MIME not persisted"
    assert "text/x-ssa=nuka-player.desktop" in mime_text, "Custom .ass MIME not persisted"
    iso_bridge.removeCustomAssociation("text/x-ssa")
    assert "text/x-ssa=" not in mimeapps_file.read_text(encoding="utf-8"), "Custom MIME remove failed"

    print(
        "[OK] Persistence & live reactivity verified "
        "(Hyprland Lua, QFileSystemWatcher theme, wallpaper.json, locale.json, fcitx5/profile, "
        "mimeapps.list, soundscape.json, scheduler.toml, vault-index.json + ~/.ssh)"
    )


def main() -> int:
    out_dir = (
        Path(sys.argv[1])
        if len(sys.argv) > 1
        else (REPO_ROOT / "docs" / "design" / "desktop" / "renders")
    )
    out_dir.mkdir(parents=True, exist_ok=True)

    gui_mod = _load_gui_module()
    app = QGuiApplication(sys.argv)

    with tempfile.TemporaryDirectory(prefix="nuka-settings-preview-") as tmp_root:
        tmp_dir = Path(tmp_root)
        avatar = tmp_dir / "avatar.png"
        gui_mod._crop_login_picture(REPO_ROOT / "assets/wallpapers/nuka-alabaster.jpg", avatar)
        picture = gui_mod.QImage(str(avatar))
        assert picture.width() == picture.height() == 256
        assert picture.pixelColor(0, 0).alpha() == 0 and picture.pixelColor(128, 128).alpha() == 255
        _verify_hypr_lua_persistence(gui_mod, tmp_dir)
        policy_path = tmp_dir / "policy.toml"
        bridge = gui_mod.SettingsBridge(preview_mode=True, policy_path=policy_path)
        _seed_isolated_proxy_preview(bridge, tmp_dir)

        app.setFont(QFont(bridge.uiFont, 10))

        engine = QQmlApplicationEngine()
        warnings: list[str] = []
        engine.warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
        engine.rootContext().setContextProperty("settingsBridge", bridge)
        engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))

        if not engine.rootObjects():
            print("ERROR: Main.qml produced no root objects", file=sys.stderr)
            for w in warnings:
                print("  QML warning:", w, file=sys.stderr)
            return 1

        win = engine.rootObjects()[0]
        win.setProperty("previewBackdrop", True)
        win.setWidth(1280)
        win.setHeight(720)
        win.show()

        # (filename, tab_id, polarity, lang)
        shots = [
            ("render-settings-proxy.png", "proxy", "dark", "en_US.UTF-8"),
            ("render-settings-ai.png", "ai-harnesses", "dark", "en_US.UTF-8"),
            ("render-settings-appearance.png", "appearance", "dark", "en_US.UTF-8"),
            ("render-settings-displays.png", "displays", "dark", "en_US.UTF-8"),
            ("render-settings-audio.png", "audio", "dark", "en_US.UTF-8"),
            ("render-settings-keybindings.png", "keybindings", "dark", "en_US.UTF-8"),
            ("render-settings-input.png", "input", "dark", "en_US.UTF-8"),
            ("render-settings-language.png", "language", "dark", "en_US.UTF-8"),
            ("render-settings-default-apps.png", "default-apps", "dark", "en_US.UTF-8"),
            ("render-settings-default-apps-light.png", "default-apps", "light", "zh_CN.UTF-8"),
            ("render-settings-vault.png", "vault", "dark", "en_US.UTF-8"),
            ("render-settings-power.png", "power", "dark", "en_US.UTF-8"),
            ("render-settings-system.png", "system", "dark", "en_US.UTF-8"),
            ("render-settings-appearance-light.png", "appearance", "light", "en_US.UTF-8"),
            ("render-settings-language-zh-light.png", "language", "light", "zh_CN.UTF-8"),
            ("render-settings-vault-light.png", "vault", "light", "zh_CN.UTF-8"),
            ("render-settings-proxy-light.png", "proxy", "light", "en_US.UTF-8"),
        ]
        state = {"idx": 0}

        def capture_next() -> None:
            i = state["idx"]
            if i >= len(shots):
                if warnings:
                    print(f"QML WARNINGS ({len(warnings)}):", file=sys.stderr)
                    for w in warnings:
                        print(" ", w, file=sys.stderr)
                else:
                    print("Zero QML warnings.")
                app.quit()
                return

            fname, tab_id, polarity, lang = shots[i]
            if bridge.themePolarity != polarity:
                bridge.setThemePolarity(polarity)
            if bridge.uiLang != lang:
                bridge.applyLanguage(lang)
            bridge.setActiveTab(tab_id)
            bridge.clearToast()

            def grab() -> None:
                try:
                    assert isinstance(win, QQuickWindow)
                    img = win.grabWindow()
                    dest = out_dir / fname
                    ok = img.save(str(dest))
                    print(f"[{'OK' if ok else 'FAIL'}] {dest} ({img.width()}x{img.height()})")
                    state["idx"] += 1
                    QTimer.singleShot(80, capture_next)
                except Exception as exc:  # noqa: BLE001
                    print(f"ERROR grabbing {fname}: {exc}", file=sys.stderr)
                    app.exit(1)

            QTimer.singleShot(240, grab)

        QTimer.singleShot(25000, lambda: app.exit(2))
        QTimer.singleShot(250, capture_next)
        rc = app.exec()
        return 1 if warnings else rc


if __name__ == "__main__":
    sys.exit(main())
