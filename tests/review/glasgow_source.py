"""Isolate underpass admission from the display and the network."""
from hashlib import sha256
from math import cosh, pi
from pathlib import Path
import sys
from unittest.mock import patch

sys.path.insert(0,str(Path(__file__).resolve().parents[2]/"game/live"))
import source

errors=[]
cases=0

def line(key,category,*points,**extra):
    return ("transportation",key,{"class":category,**extra},[(x/1000,y/1000) for x,y in points])

def review(title, expected, *, start=401,end=431,mid=None,extra=(),rail=True,
           kind="secondary",left=True,right=True,**attrs):
    global cases
    cases+=1
    options={"brunnel":"tunnel","layer":-1,"oneway":1,**attrs}
    pts=[(start,500),*(mid or []),(end,500)]
    crossing=(start+end)*.5
    rows=[line(7,kind,*pts,**options)]
    if left: rows.append(line(20,kind,(start-100,500),(start,500)))
    if right: rows.append(line(21,kind,(end,500),(end+80,500)))
    if rail: rows.append(line(5,"rail",(crossing,350),(crossing,700),subclass="rail"))
    rows.extend(extra)
    def test(order):
        with patch.object(source,"vectors",return_value=iter(order)):
            scene=source.generate(b"",None,1000.)
        target=[(x/1000,y/1000) for x,y in pts]
        hits=[r for r in scene["roads"] if tuple(r[0])==target[0] and tuple(r[1])==target[1]]
        if len(hits)!=int(expected) or (hits and hits[0][6]!=1):
            errors.append(title)
            print("FAIL",title,"expected",expected,"observed",hits)
    test(rows)
    test(rows[::-1])

for kind in ["primary","secondary","tertiary"]:
    review(kind,True,kind=kind)
for kind in ["service","motorway","track","minor"]:
    review(kind,False,kind=kind)
review("straight 59.99m",True,end=460.99)
review("straight 60m",True,end=461)
review("straight 60.01m",False,end=461.01)
review("bent long",False,mid=[(416,544)])
review("no entrance",False,left=False)
review("no departure",False,right=False)
review("missing track",False,rail=False)
review("deeper tunnel",False,layer=-2)
review("surface",False,layer=0)
review("private",False,access="private")
review("closed",False,access="no")
review("motorcar restriction",False,motorcar="no")
review("restricted entrance",False,left=False,extra=[line(8,"secondary",(300,500),(401,500),vehicle="private")])
review("restricted departure",False,right=False,extra=[line(8,"secondary",(431,500),(531,500),motor_vehicle="no")])
review("road intersects wall",False,extra=[line(8,"primary",(380,506),(452,506))])
review("second underpass crosses",False,extra=[
    line(8,"secondary",(417,484),(417,516),layer=-1,brunnel="tunnel"),
    line(9,"secondary",(417,380),(417,484)),
    line(10,"secondary",(417,516),(417,590)),
    line(11,"rail",(390,495),(450,495),subclass="rail")])
review("road crosses",False,extra=[line(6,"primary",(417,300),(417,680))])
review("contained in building",False,extra=[("building",9,{"render_height":10},
       [(.391,.484),(.440,.484),(.440,.518),(.391,.518),(.391,.484)])])
review("clipped by tile",False,start=-8,end=12)
review("rail tunnel",False,rail=False,extra=[line(5,"rail",(416,350),(416,700),subclass="rail",brunnel="tunnel")])
review("collinear rail",False,rail=False,extra=[line(5,"rail",(385,500),(430,500),subclass="rail")])
review("no twin by coincidence",False,rail=False,extra=[
    line(8,"secondary",(511,500),(535,500),layer=-1,brunnel="tunnel"),
    line(9,"secondary",(535,500),(600,500)),
    line(10,"rail",(519,450),(519,570),subclass="rail")])

if len(sys.argv)>1:
    for y,digest,count in [(5681,"4a18ed84c94149db83a70a2a2e5947e6e9a4fcf52dbfb465887b8c8a58b9d810",2),
                            (5682,"1aa507199ea4b3f227f7b743dc71c5115e01c2e1475eb7041d0f329714e07974",0)]:
        raw=(Path(sys.argv[1])/f"w{y}").read_bytes()
        assert sha256(raw).hexdigest()==digest
        span=source.SPAN/cosh(pi*(1-2*(y+.5)/source.N))
        scene=source.generate(raw,None,span)
        extracted=[tuple(tuple(round(v,8) for v in q) for q in p) for layer,key,t,p in source.vectors(raw)
                   if layer=="transportation" and t.get("class")=="secondary"
                   and t.get("brunnel")=="tunnel" and (p[0][0]-1)*span>-315]
        hit=[r for r in scene["roads"] if (tuple(r[0]),tuple(r[1])) in extracted]
        print("Real Glasgow tile",y,len(hit),"short spans")
        assert len(hit)==count
print(cases,"synthetic cases in both orders. Failures",sorted(set(errors)))
assert not errors
