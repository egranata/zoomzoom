"""Exercise the two fixture drivers' interruption paths in disposable scripts."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/"tests/elko"))
from roundtrip import itinerary

HOOK='''extends "{driver}.gd"

var frames_seen := 0

func _initialize():
	physics_frame.connect(inject)
	super()

func inject():
	if not root.get_child_count(): return
	frames_seen+=1
	var game=root.get_child(0)
	if frames_seen==12:
		print("Inject first event")
		{event}
	if frames_seen==24:
		print("Inject blocked stream then focus loss")
		var p=Vector2(game.car.position.x,game.car.position.z)
		game.district.stream.required[Vector2i((p/250).floor())]="missing-fixture"
		game.guard_scenery(p)
		game.notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
		print("Blocked ",game.blocked_at.is_finite()," pressed ",game.pressed)
	if frames_seen==30:
		printerr("unexpected continuation")
		quit(2)
'''


def probe(home,driver,event,continues=False,gui=False):
    wrapper=home/"probe.gd"
    wrapper.write_text(HOOK.format(driver=driver,event=event))
    display=["--disable-vsync","--audio-driver","Dummy","--resolution","640x360"] if gui else ["--headless"]
    result=subprocess.run([ROOT/"dist/Drive",*display,"--fixed-fps","60","--script",wrapper,
                           "--","--elko","--approach","1","--profile-stream",home/"plan.json"],
                          text=True,env=dict(os.environ,XDG_DATA_HOME=home),stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT,timeout=35)
    print(driver,event,display,result.returncode,result.stdout[-500:],flush=True)
    assert result.returncode==1 and "FAILED interruption" in result.stdout
    assert ("Blocked true pressed P" in result.stdout)==continues
    assert "Inject first event" in result.stdout and "SCRIPT ERROR" not in result.stdout


if __name__=="__main__":
    with TemporaryDirectory() as tmp:
        home=Path(tmp)
        for driver in ("roundtrip","roundtrip_render"):
            shutil.copy(ROOT/"tests/elko"/(driver+".gd"),home)
        (home/"plan.json").write_text(json.dumps(itinerary()))
        focus="game.notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)"
        step="game.car.position.x+=1.10"
        probe(home,"roundtrip",focus)
        probe(home,"roundtrip",step)
        probe(home,"roundtrip_render",focus,True)
        if "--gui" in sys.argv:
            probe(home,"roundtrip_render",focus,True,True)
            probe(home,"roundtrip_render",step,True,True)
            probe(home,"roundtrip_render","game.car.position.x+=1.30",False,True)
