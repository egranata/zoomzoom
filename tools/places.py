"""Refresh the small location index from the authored starts and place records."""
import json
from pathlib import Path
game = Path(__file__).resolve().parents[1]/'game'
city = json.loads((game/'city.json').read_bytes())
names = json.loads((game/'city_places.json').read_bytes())
places = []


def add(name, point, origin, start=None):
    place = dict(label=name,lat=round(origin['lat']-point[1]/origin['north_per_degree'],7),
                 lon=round(origin['lon']+point[0]/origin['east_per_degree'],7))
    if start is not None:
        place['start'] = start
    places.append(place)


for folder,first,titles in [
    ('seattle',200,['South Lake Union','Lake Union waterfront','Fourth Avenue','I-90 floating bridge',
                    'Mercer Street','Space Needle','Seattle Great Wheel']),
    ('elko',100,['I-80 eastbound','I-80 westbound','East Hills','Downtown Elko']),
    ('pack',12,['South of Lolo','Hamilton','West of Missoula','Polson'])]:
    catalog = json.loads((game/'m3'/folder/'catalog.json').read_bytes())
    suffix = dict(seattle='Seattle, WA',elko='Elko, NV',pack='MT')[folder]
    for i,title in enumerate(titles):
        add(title+', '+suffix,catalog['spawns'][i]['point'],catalog.get('origin',city['origin']),first+i)
for title,start,p in [('North Higgins',10,(3592.664,-4223.136)),('Hunter Bay Coffee',11,(2818,-4608.04)),
                      ('Beartracks Bridge',7,city['spawns'][3]['point']),('Brooks & Reserve',0,(-165.395,90.628)),
                      ('Missoula city limits',9,(-965.237,491.348)),('Lolo',5,city['spawns'][1]['point'])]:
    add(title+', Missoula, MT',p,city['origin'],start)
for b in city['buildings']:
    title = names.get(b['id'],{}).get('name','')
    if title and len(title)>3:
        add(title+', Missoula, MT',[sum(axis)/len(b['points']) for axis in zip(*b['points'])],city['origin'])
# USGS GNIS, feature 858035
places.append(dict(label="Jackpot, NV",lat=41.9832443,lon=-114.6747587))
(game/'places/index.json').write_text(json.dumps(places,indent=1,ensure_ascii=False)+'\n')
