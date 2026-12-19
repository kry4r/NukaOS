"""Exercise display selection and ESP theme sync in an isolated directory."""

from pathlib import Path
import os
import runpy
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
limine = runpy.run_path(str(ROOT / "tools/nuka-sync-limine-theme"))


class BootTests(unittest.TestCase):
    def test_theme_sync_preserves_boot_options_and_entries(self):
        with tempfile.TemporaryDirectory() as tmp:
            esp = Path(tmp)
            assets = esp / "assets"
            assets.mkdir()
            (assets / "theme.conf").write_bytes((ROOT / "branding/limine/theme.conf").read_bytes())
            (assets / limine["WALLPAPER"]).write_bytes(b"fixture")
            conf = esp / "limine.conf"
            conf.write_text("timeout: 7\n/Another OS\n")
            limine["sync"](esp, assets, True)
            self.assertEqual(conf.read_text(), "timeout: 7\n/Another OS\n")
            self.assertFalse((esp / "limine").exists())
            entries = "/+NukaOS\n    //linux\n        protocol: linux\n        cmdline: rd.luks.name=fixture\n    //Snapshots\n/Windows\n"
            conf.write_text("timeout: 7\ndefault_entry: 4\ninterface_branding_color: d4af37\n" + entries)
            limine["sync"](esp, assets, True)
            result = conf.read_text()
            self.assertIn("timeout: 7\ndefault_entry: 4\n", result)
            self.assertIn("interface_resolution: 1920x1080", result)
            self.assertIn("        resolution: 1920x1080x32\n", result)
            self.assertIn("cmdline: rd.luks.name=fixture video=1920x1080\n", result)
            self.assertIn("/Windows\n", result)
            self.assertNotIn("d4af37", result)
            limine["sync"](esp, assets, True)
            self.assertEqual(conf.read_text(), result)

            # Bare metal sync leaves kernel resolution untouched and upgrades collapsed /NukaOS
            conf.write_text("timeout: 3\n/NukaOS\n    //linux\n        protocol: linux\n        cmdline: quiet\n")
            limine["sync"](esp, assets, False)
            bm = conf.read_text()
            self.assertIn("/+NukaOS\n", bm)
            self.assertNotIn("interface_resolution:", bm)
            self.assertNotIn("resolution:", bm)

    @unittest.skipUnless(os.name == "posix", "uses Bash and awk")
    def test_guest_display_selection(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            log = base / "calls"
            for name, command in [
                ("systemd-detect-virt", 'test "$GUEST" = 1'),
                ("xrandr", 'if [ "$1" = --query ]; then cat "$FIXTURE"; else echo "$@" >> "$CALLS"; fi'),
            ]:
                tool = base / name
                tool.write_text("#!/bin/sh\n" + command + "\n")
                tool.chmod(0o755)
            fixture = base / "modes"
            fixture.write_text("""Virtual-1 connected primary 1024x768+0+0
   1024x768 60.00*
   1920x1080 60.00
   1280x720 60.00
Display-2 connected 800x600+0+0
   800x600 60.00*
   3840x2160 60.00
   1600x900 60.00
Virtual-3 connected 1024x768+0+0
   1024x768 60.00*
Virtual-4 connected 1280x720+0+0
   1280x720 60.00*
HDMI-1 disconnected
""")
            # Do not execute any host-provided Xsetup during tests.
            script = (ROOT / "branding/sddm/Xsetup").read_text().replace("/usr/share/sddm/scripts/Xsetup", "/nonexistent")
            env = dict(os.environ, PATH=f"{base}:/usr/bin:/bin", FIXTURE=str(fixture), CALLS=str(log))
            subprocess.run(["bash", "-c", script], env=dict(env, GUEST="0"), check=True)
            self.assertFalse(log.exists())
            subprocess.run(["bash", "-c", script], env=dict(env, GUEST="1"), check=True)
            calls = log.read_text()
            self.assertIn("--output Virtual-1 --mode 1920x1080", calls)
            self.assertIn("--output Display-2 --mode 1600x900", calls)
            self.assertIn("--output Virtual-3 --mode nuka-720p", calls)
            self.assertNotIn("Virtual-4", calls)
            self.assertNotIn("HDMI-1", calls)


if __name__ == "__main__":
    unittest.main()
