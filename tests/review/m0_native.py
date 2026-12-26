"""Independent Linux export test. Run with python3 tests/review/m0_native.py."""
import os
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory

from PIL import Image


def check(args, cwd, env, expect_success=True):
    print("+", *args, flush=True)
    result = subprocess.run(args, cwd=cwd, env=env, timeout=180)
    if expect_success and result.returncode:
        raise RuntimeError(f"command failed with {result.returncode}")
    if not expect_success and result.returncode <= 0:
        raise RuntimeError(f"expected an error exit, got {result.returncode}")


def test():
    root = Path(__file__).resolve().parents[2]
    with TemporaryDirectory(prefix="drive review ") as work:
        base = Path(work)
        build = base / "clean build"
        prefix = base / "installed"
        env = dict(os.environ, HOME=work, XDG_CACHE_HOME=work)
        for key in ("DISPLAY", "WAYLAND_DISPLAY", "SDL_VIDEODRIVER", "LD_LIBRARY_PATH"):
            env.pop(key, None)
        check(["cmake", "-S", root, "-B", build, "-G", "Ninja",
               "-DCMAKE_BUILD_TYPE=Release"], base, env)
        check(["cmake", "--build", build, "--parallel", "3"], base, env)
        check(["cmake", "--install", build, "--prefix", prefix], base, env)
        installed = base / "moved export"
        prefix.rename(installed)
        build.rename(base / "unavailable")
        if not os.access(installed / "bin/drive", os.X_OK):
            raise AssertionError("No executable game in export")
        smoke = installed / "bin/drive-smoke"
        args = [smoke, "--headless", "--frames", "193", "--capture"]
        for name in ("a.ppm", "repeat capture.ppm"):
            check([*args, name], base, env)
            with Image.open(base / name) as im:
                im.load()
                if im.width < 160 or im.height < 90:
                    raise AssertionError("Unexpectedly small frame")
                extrema = im.convert("RGB").getextrema()
                if any(hi - lo < 20 for lo, hi in extrema):
                    raise AssertionError("Capture looks blank")
                colors = im.convert("RGB").resize((96, 54), Image.Resampling.NEAREST).getcolors(96 * 54)
                orange = sum(n for n, (r, g, b) in colors if r > 1.4*g and g > 1.5*b)
                greens = [g for n, (r, g, b) in colors if g > max(r, b) and n >= 30]
                if orange < 10 or len(greens) < 2 or max(greens) - min(greens) < 10:
                    raise AssertionError(f"Missing body or checker tiles: {orange=} {greens=}")
                print("capture", im.size, extrema, orange, greens)
        check([*args, base / "absent" / "invalid.ppm"], base, env, False)
        check([smoke, "--headless", "--frames", "42junk"], base, env, False)


if __name__ == "__main__":
    test()
