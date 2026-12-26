"""Change only disposable copies of the game and user data."""
import tempfile, pathlib, shutil, os, json, subprocess
root = pathlib.Path(__file__).resolve().parents[2]
with tempfile.TemporaryDirectory() as tmp:
    data = pathlib.Path(tmp)/"data"
    project = shutil.copytree(root/"game", pathlib.Path(tmp)/"project")
    pack = project/"m3/pack"
    source = pack/"3.bin"
    good = source.read_bytes()
    bad = good[:-1]+bytes([good[-1]^1])
    sha = json.loads((pack/"catalog.json").read_bytes())["bands"]["3"]["sha"]
    def run(*args, script="m3_cache_drive"):
        result = subprocess.run([root/".deps/godot","--headless","--fixed-fps","60","--path",project,
                                 "--script",root/"tests/review"/(script+".gd"),"--",*args],
                                env=dict(os.environ,XDG_DATA_HOME=str(data)), capture_output=True, text=True, timeout=90)
        print(script,args,result.stdout.strip().splitlines()[2:],result.stderr[:400], flush=True)
        assert not result.returncode and "ERROR:" not in result.stderr
        assert not list(data.rglob("*.tmp"))
    run()
    cache, = data.rglob(sha+".bin")
    assert cache.read_bytes()==good
    source.unlink()
    run("--warm","--offline-cache","--origin-port","9")
    run("--warm")
    cache.unlink()
    run("--missing")
    source.write_bytes(bad)
    run("--missing")
    assert not cache.exists()
    source.write_bytes(good)
    for damaged in [bad,good[:50]]:
        cache.write_bytes(damaged)
        run("--missing","--offline-cache")
        run("--repair")
        assert cache.read_bytes()==good
    cache.unlink()
    run("--blocked","--repair-fixture","--missoula","--approach","6","--offline-cache",script="m3_drive")
    for path in [pack/"catalog.json",pack/"catalog.sha256",pack.parent/"terrain.bin"]:
        original=path.read_bytes()
        path.write_bytes(original[:-1]+bytes([original[-1]^1]))
        run("--fallback","--missoula","--start","south",script="m3_drive")
        path.write_bytes(original)
