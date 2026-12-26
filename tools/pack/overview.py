"""Small vector overview for the launcher. World metres to menu logical pixels."""
import json
from pathlib import Path
root = Path(__file__).resolve().parents[2]
city = json.loads((root/'game/city.json').read_text())
layers = [[],[],[],[]]
for road in city['roads']+city['rivers']:
    typ = road.get('tags',{}).get('highway','river')
    if typ in ('service','track'): continue
    layer = 3 if typ=='river' else 2 if typ in ('motorway','trunk','primary') else 1 if typ in ('secondary','tertiary','motorway_link') else 0
    pts = [(390+x*.04,258+z*.04) for x,z in road['points']]
    if all(y<0 for _,y in pts): continue
    layers[layer].append("M"+" ".join("%.1f,%.1f"%p for p in pts))
with (root/'game/art/overview.svg').open('w') as f:
    print('<svg xmlns="http://www.w3.org/2000/svg" width="1560" height="1440" viewBox="0 0 780 720"><rect width="780" height="720" fill="#112c36"/>',file=f)
    for i,color,width in [(3,'#27738a',5),(0,'#26434c',.68),(1,'#40616b',1.2),(2,'#789193',1.8)]:
        print(f'<path fill="none" stroke="{color}" stroke-width="{width}" d="{"".join(layers[i])}"/>',file=f)
    print('</svg>',file=f)
