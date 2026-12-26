"""Join OSM footprint and tenant evidence without assigning nearby businesses."""
import argparse
import collections
import json
import math
from pathlib import Path
import xml.etree.ElementTree as ET

from pack import ROOT, Projection, tags, distance2

BUSINESS = ('shop','amenity','tourism','office','craft','leisure','healthcare')
STYLE = ('building:colour','roof:colour','roof:shape','building:material','roof:material')
GROUPS = {
    'restaurant': {'restaurant','fast_food','cafe','bar','pub','ice_cream'},
    'casino': {'casino','gambling'},
    'fuel': {'fuel'},
    'hotel': {'hotel','motel','guest_house','hostel'},
    'auto': {'car','car_wash','car_parts','car_repair','tyres'},
    'civic': {'church','school','place_of_worship','fire_station','kindergarten',
              'library','post_office','community_centre','museum','childcare'},
    'industrial': {'storage_rental','warehouse','industrial','factory','barn'},
    'office': {'dentist','veterinary','bank','clinic','doctor','doctors','hospital'},
    'residential': {'house','apartments','apartment','dormitory','residential'},
    'canopy': {'roof','canopy'},
}
HEIGHT = {'hotel':10.5, 'restaurant':4.8, 'fuel':5, 'casino':5.5,
          'auto':6.5, 'office':6.8, 'civic':8, 'industrial':7.5,
          'residential':9.5, 'retail':5.8, 'canopy':5.5}


def classify(t):
    field = next((k for k in BUSINESS if t.get(k)), 'building')
    category = t[field]
    kind = next((g for g,values in GROUPS.items() if category in values), None)
    fallback = {'office':'office','healthcare':'office','craft':'industrial'}
    return category, kind or fallback.get(field,'retail')


def contains(point, ring):
    """Even/odd rule on the actual polygon. Include points on its boundary."""
    x,z = point
    result = False
    for a,b in zip(ring,ring[1:]+ring[:1]):
        if distance2(point,a,b)<1e-6:
            return True
        if (a[1]>z)!=(b[1]>z) and x < a[0]+(b[0]-a[0])*(z-a[1])/(b[1]-a[1]):
            result = not result
    return result


def tenants(buildings, sources, projection):
    # Only compare tenants to footprints intersecting their grid cell.
    cells = collections.defaultdict(list)
    for b in buildings:
        xs,zs = zip(*b['points'])
        for i in range(math.floor(min(xs)/50),math.floor(max(xs)/50)+1):
            for j in range(math.floor(min(zs)/50),math.floor(max(zs)/50)+1):
                cells[i,j].append(b)
    matches = collections.defaultdict(dict)
    for source in sources:
        with source.open('rb') as stream:
            for _,n in ET.iterparse(stream):
                if n.tag == 'node':
                    t = tags(n)
                    if t.get('name') and any(key in t for key in BUSINESS):
                        p = projection.local(float(n.get('lon')),float(n.get('lat')))
                        choices = [b for b in cells[p[0]//50,p[1]//50] if contains(p,b['points'])]
                        if len(choices)==1:
                            matches[choices[0]['id']][n.get('id')] = t
                if n.tag in ('node','way','relation'):
                    n.clear()
    return matches


def describe(building, nodes):
    footprint = building['tags']
    key = building['id']
    occupants = sorted(nodes.items(), key=lambda pair: int(pair[0]))
    if footprint.get('name') or not occupants:
        evidence = footprint
        confidence = 'footprint'
        source = 'way/'+key
    else:
        node,evidence = occupants[0]
        confidence = 'inside'
        source = 'node/'+node
    name = evidence.get('name','')
    category,kind = classify(evidence)
    if not name and not any(k in footprint for k in STYLE+BUSINESS) and footprint.get(
            'building') not in ('commercial','retail','school','apartments','warehouse','church','roof'):
        return None
    inferred_height = HEIGHT[kind]
    if category in ('department_store','supermarket','outdoor'):
        inferred_height = 9.0
    measured = 'height' in footprint or 'building:levels' in footprint
    values = dict(name=name,category=category,type=kind,
                  height=building['height'] if measured else inferred_height,
                  height_source='osm' if measured else 'estimate',
                  confidence=confidence,source=source,
                  tenants=list(dict.fromkeys(t['name'] for _,t in occupants)),
                  tenant_nodes=[n for n,_ in occupants])
    values.update({k:footprint[k] for k in STYLE if k in footprint})
    return values


def make_places(pack, sources):
    data = json.loads(pack.read_text())
    projection = Projection(data['origin']['lon'],data['origin']['lat'])
    matches = tenants(data['buildings'], sources, projection)
    return {b['id']:row for b in data['buildings']
            if (row:=describe(b,matches[b['id']])) is not None}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--pack',type=Path,default=ROOT/'game/corridor.json')
    parser.add_argument('--xml',action='append',type=Path)
    parser.add_argument('--output',type=Path,default=ROOT/'game/places.json')
    args = parser.parse_args()
    entries = make_places(args.pack,args.xml or [ROOT/'.deps/geo/missoula.osm', ROOT/'.deps/geo/corridor.osm'])
    args.output.write_text(json.dumps(entries,sort_keys=True,ensure_ascii=False,indent=2)+'\n')
    print(len(entries),'entries,',sum(bool(v['name']) for v in entries.values()),'named')
    print(collections.Counter(v['type'] for v in entries.values()))
