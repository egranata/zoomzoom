"""Run independent viewport controls and negative replay probes on a copied release."""
import os
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory

ROOT=Path(__file__).resolve().parents[2]
with TemporaryDirectory(prefix="controls release ") as tmp:
    path=Path(tmp)
    shutil.copytree(ROOT/"dist",path/"release")
    app=path/"release/Drive"
    env=dict(os.environ,XDG_DATA_HOME=str(path/"data"),XDG_CACHE_HOME=str(path/"cache"),
             XDG_CONFIG_HOME=str(path/"config"))

    def invoke(*options):
        return subprocess.run([app,"--headless","--fixed-fps","60",*options],cwd=path,env=env,
                              text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=100)

    playback=path/"input.txt"
    for digit in "123456789":
        playback.write_text("W\n"+digit+"\n")
        result=invoke("--","--track","--replay",playback)
        assert result.returncode>0 and "Unknown replay key" in result.stdout,(digit,result.stdout[-500:])
    print("Rejected all nine numeric replay commands",flush=True)
    for options in (["--menu","--exit-only"],["--menu"]):
        result=invoke("--script",ROOT/"tests/review/controls.gd","--",*options)
        print(result.stdout,flush=True)
        assert result.returncode==0 and "PASS before menu Escape" in result.stdout
        assert "FAIL" not in result.stdout and "ERROR:" not in result.stdout
