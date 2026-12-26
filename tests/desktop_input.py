"""Target a temporary Drive window by child PID, without global keyboard injection."""
from Xlib import X, display, protocol, XK
from tempfile import TemporaryDirectory
import subprocess, time, csv, pathlib

d = display.Display()
root = d.screen().root
def window(pid):
    for wid in root.get_full_property(d.intern_atom('_NET_CLIENT_LIST'), X.AnyPropertyType).value:
        w = d.create_resource_object("window", wid)
        prop = w.get_full_property(d.intern_atom('_NET_WM_PID'), X.AnyPropertyType)
        if prop and prop.value[0] == pid:
            return w

def send(key, down):
    event = protocol.event.KeyPress if down else protocol.event.KeyRelease
    win.send_event(event(time=X.CurrentTime, root=root, window=win, child=X.NONE,
        root_x=0,root_y=0,event_x=0,event_y=0,state=0,same_screen=1,
        detail=d.keysym_to_keycode(XK.string_to_keysym(key))))
    d.sync()

with TemporaryDirectory() as tmp:
    log = pathlib.Path(tmp)/'keys.csv'
    p = subprocess.Popen(['dist/Drive','--audio-driver','Dummy','--','--record',str(log)])
    try:
        for _ in range(160):
            win = window(p.pid)
            if win: break
            time.sleep(.1)
        assert win
        # The window appears before the Vulkan menu has rendered.
        time.sleep(3)
        for x,y in [(455,612),(960,172)]:
            for event in [protocol.event.MotionNotify,protocol.event.ButtonPress,protocol.event.ButtonRelease]:
                win.send_event(event(time=X.CurrentTime,root=root,window=win,child=X.NONE,
                    root_x=0,root_y=0,event_x=x,event_y=y,state=0,same_screen=1,
                    detail=0 if event==protocol.event.MotionNotify else 1))
                d.sync()
                time.sleep(.1)
        for _ in range(100):
            if log.exists(): break
            time.sleep(.1)
        assert log.exists()
        time.sleep(1)
        send('Up',True)
        time.sleep(1.6)
        send('Up',False)
        for key in ('f','q'):
            send(key,True)
            time.sleep(.11)
            send(key,False)
        time.sleep(.35)
        send('space',True)
        time.sleep(.2)
        send('space',False)
        send('Down',True)
        time.sleep(2)
        send('Down',False)
        send('c',True)
        time.sleep(.12)
        send('c',False)
        time.sleep(1.3)
        snapshot = log.read_text().rsplit("\n",1)[0]
        rows = list(csv.DictReader(snapshot.splitlines()))
        print(len(rows),max(float(r['mph']) for r in rows),rows[-1]['camera'])
        assert max(float(r['mph']) for r in rows)>3
        assert rows[-1]['camera']=='overhead'
        assert any(float(r['cruise_mph'])>3 for r in rows)
        assert any(r['turn']=='-1' and r['flash']=='true' for r in rows)
        assert any(r['handbrake']=='true' and r['cruise_mph']=='0' for r in rows)
        assert rows[-1]['gear']=='-1'
    finally:
        p.terminate()
        p.wait(timeout=5)
