"""Exercise the exported template completely outside the project tree."""
import argparse
import os
import re
import shutil
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[2]


def verify(binary, desktop):
    with TemporaryDirectory(prefix="Drive relocation ") as folder:
        base = Path(folder)
        export = base / "Game copy"
        shutil.copytree(binary.parent, export)
        exe = export / binary.name
        env = dict(os.environ, XDG_CACHE_HOME=str(base / "cache"),
                   XDG_DATA_HOME=str(base / "data"), XDG_CONFIG_HOME=str(base / "config"))
        capture = base / "check odd viewport.png"
        options = (["--resolution", "853x481", "--windowed", "--audio-driver", "Dummy"]
                   if desktop else ["--headless"])
        args = [exe, *options, "--", "--smoke"]
        if desktop:
            args.extend(["--capture", capture])

        def run():
            p = subprocess.run(args, env=env, cwd=base, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, text=True, timeout=40)
            print(p.stdout)
            p.check_returncode()
            if "ERROR:" in p.stdout:
                raise AssertionError("Godot error despite clean exit")
            match = re.search(r"PASS M0 ticks=180 body_y=([0-9.+-]+)", p.stdout)
            if not match or not 0.42 < float(match[1]) < 0.58:
                raise AssertionError("Missing expected settled body")
            if desktop:
                from PIL import Image
                with Image.open(capture) as im:
                    pixels = im.convert("RGB").resize((80, 45))
                    colors = pixels.getcolors(3600)
                    if len(colors) < 10 or max(n for n, _ in colors) > 3550:
                        raise AssertionError("Suspiciously uniform screenshot")
                    print(im.size, len(colors), "downscaled colors")
                capture.unlink()

        run()
        run()  # warm cache
        libs = list(export.rglob("*.so"))
        if not libs:
            raise AssertionError("Expected native library in exported files")
        for lib in libs:
            lib.rename(lib.with_suffix(".removed"))
        p = subprocess.run([exe, "--headless", "--", "--smoke"], cwd=base,
                           env=env, text=True, stdout=subprocess.PIPE,
                           stderr=subprocess.STDOUT, timeout=12)
        if "PASS M0" in p.stdout or p.returncode == 0:
            raise AssertionError("Smoke test accepted export without native library")
        print("Broken export rejected as expected")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--desktop", action="store_true")
    parser.add_argument("--binary", type=Path, default=ROOT / "dist/Drive")
    args = parser.parse_args()
    verify(args.binary.resolve(), args.desktop)
