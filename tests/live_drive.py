"""Direct public-source drives and optional street-level captures in the Linux export."""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def drive(home, city, online, *options, pictures=None):
    graphical = pictures is not None
    args = ['--menu', '--online' if online else '--offline-cache', *options, city]
    display = ['--disable-vsync','--audio-driver','Dummy'] if graphical else ['--headless']
    cmd = ['/usr/bin/time','-f','RSS KiB %M',ROOT/'dist/Drive',*display,'--fixed-fps','60',
           '--script',Path(__file__).with_suffix('.gd').resolve(),'--',*args]
    env = dict(os.environ,XDG_DATA_HOME=home,PICTURES=str(pictures or ''))
    if not online:
        env['PATH'] = home
    result = subprocess.run(cmd,env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=155)
    print(result.stdout,flush=True)
    assert result.returncode==0 and 'ERROR:' not in result.stdout and 'PASS '+city in result.stdout
    return next(line.split(' path ')[1] for line in result.stdout.splitlines() if line.startswith('DRIVE '))


if __name__=='__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--pictures',type=Path,help='Capture detail and base views in this folder')
    opts = parser.parse_args()
    with tempfile.TemporaryDirectory() as home:
        if opts.pictures:
            opts.pictures.mkdir(exist_ok=True,parents=True)
            for city in ('missoula','elko','seattle','boise'):
                for enabled in (True,False):
                    mode = [] if enabled else ['--no-enhancements']
                    drive(home,city,enabled,'--picture','--short',*mode,pictures=opts.pictures.resolve())
        else:
            for options in ([],['--vectors']):
                trace = drive(home,'boise',True,*options)
                assert trace == drive(home,'boise',False,*options)
                assert trace == drive(home,'boise',False,*options)
